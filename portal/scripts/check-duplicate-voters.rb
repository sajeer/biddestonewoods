# Audit @household_voters for duplicate street numbers (more than 1 voter per household)
# and notify @leadership via a native Discourse Private Message (which also emails officers).
#
# Features:
#   - Normalizes each active, unsuspended @household_voters member's "Street Number" field
#   - Deduplicates alerts via TopicCustomField (never spams @leadership on repeat runs)
#   - Replies on the existing open alert PM if the set of conflicting lots changes
#   - Auto-closes the open alert PM once all duplicates are resolved
#
# Usage (from WSL 2 Ubuntu or Linux):
#   # Safe preview (no PM created or modified):
#   docker exec -i -e DRY_RUN=1 app rails runner - < ~/biddestone-woods/portal/scripts/check-duplicate-voters.rb
#
#   # Live check (notifies @leadership only if > 1 voter shares a street number):
#   docker exec -i app rails runner - < ~/biddestone-woods/portal/scripts/check-duplicate-voters.rb

require "digest"

SIG_KEY = "biddestone_duplicate_voters_signature"
ALERT_TITLE = "Action needed: Multiple @household_voters detected at the same street number"

dry_run = ENV["DRY_RUN"] == "1"

voters_grp = Group.find_by("LOWER(name) = ?", "household_voters")
leadership_grp = Group.find_by("LOWER(name) = ?", "leadership")
abort "ERROR: Required groups (@household_voters and @leadership) not found." unless voters_grp && leadership_grp

street_field = UserField.where("LOWER(name) IN (?)", ["street number", "street address"]).order(:id).first
abort "ERROR: 'Street Number' UserField not found in Discourse." unless street_field

field_key = "user_field_#{street_field.id}"

active_voters = voters_grp
  .users
  .where("users.id > 0")
  .where(active: true)
  .where("suspended_till IS NULL OR suspended_till <= ?", Time.zone.now)
  .order(:id)
  .to_a

custom_values = UserCustomField
  .where(user_id: active_voters.map(&:id), name: field_key)
  .pluck(:user_id, :value)
  .to_h

by_lot = Hash.new { |h, k| h[k] = [] }
missing_street = []

active_voters.each do |u|
  raw = custom_values[u.id].to_s.strip
  if raw.empty?
    missing_street << u
    next
  end
  normalized = raw[/\d+/] || raw.downcase.gsub(/\s+/, " ")
  by_lot[normalized] << u
end

duplicates = by_lot.select { |_lot, list| list.size > 1 }.sort_by { |lot, _| [lot.to_i, lot] }

puts "=== Biddestone Woods Duplicate Voter Audit (#{dry_run ? 'DRY RUN' : 'LIVE'}) ==="
puts "Active @household_voters: #{active_voters.size}"
puts "Unique street numbers:    #{by_lot.size}"
puts "Missing street number:    #{missing_street.size}"
puts "Duplicate lots (>1 vote): #{duplicates.size}"

open_topic = Topic
  .joins(:_custom_fields)
  .where(archetype: Archetype.private_message, closed: false, deleted_at: nil)
  .where(topic_custom_fields: { name: SIG_KEY })
  .order(id: :desc)
  .first

if duplicates.empty?
  puts "[OK] Every lot with a recorded Street Number has at most 1 @household_voters account."
  if open_topic
    puts "[RESOLVE] Closing open alert PM topic_id=#{open_topic.id}"
    unless dry_run
      PostCreator.create!(
        Discourse.system_user,
        topic_id: open_topic.id,
        raw: "Resolved — every Biddestone Lane street number now has at most **1** active `@household_voters` account. Closing this alert.",
        skip_validations: true,
      )
      open_topic.update_status("closed", true, Discourse.system_user)
    end
  end
  exit 0
end

signature = Digest::SHA256.hexdigest(
  duplicates.map { |lot, list| "#{lot}:#{list.map(&:id).sort.join(',')}" }.join("|")
)

rows = duplicates.map do |lot, list|
  members = list.map { |u| "@#{u.username} (`#{u.email}`)" }.join(", ")
  "| **#{lot}** | #{list.size} | #{members} |"
end

base_url = Discourse.base_url
body = <<~MD
  More than one active account in **`@household_voters`** currently shares the same Biddestone Lane **Street Number**. Per Biddestone Woods HOA rules, only **1 designated voter per lot** should hold `@household_voters`.

  | Street Number | Voters | Accounts |
  | :--- | :---: | :--- |
  #{rows.join("\n")}

  ### How to fix
  1. Open **[Groups → Household Voters](#{base_url}/g/household_voters)**.
  2. Any `@leadership` member who is also a `@household_voters` Group Owner (or a Portal Admin) can click **Remove** next to the extra account(s) for each lot listed above *(they will remain regular `@residents`)*. If you do not see a **Remove** button, ask another voting board member or a Portal Admin to remove the extra account.
  3. This alert will close automatically on the next check once each lot has at most 1 voter.
MD

if open_topic
  existing_sig = TopicCustomField.find_by(topic_id: open_topic.id, name: SIG_KEY)&.value
  if existing_sig == signature
    puts "[NO-OP] Open alert PM topic_id=#{open_topic.id} already matches current duplicates (signature=#{signature[0, 12]})."
    exit 0
  end

  puts "[UPDATE] Updating open alert PM topic_id=#{open_topic.id} with changed duplicate set (signature=#{signature[0, 12]})."
  if dry_run
    puts "\n--- Preview PM Reply ---\n#{body}"
  else
    PostCreator.create!(
      Discourse.system_user,
      topic_id: open_topic.id,
      raw: "Updated duplicate `@household_voters` list:\n\n#{body}",
      skip_validations: true,
    )
    TopicCustomField.where(topic_id: open_topic.id, name: SIG_KEY).update_all(value: signature)
    puts "[DONE] Posted update to PM topic_id=#{open_topic.id}."
  end
else
  puts "[ALERT] Creating new @leadership PM for #{duplicates.size} duplicate lot(s) (signature=#{signature[0, 12]})."
  if dry_run
    puts "\n--- Preview PM ---\nTo: @#{leadership_grp.name}\nSubject: #{ALERT_TITLE}\n\n#{body}"
  else
    post = PostCreator.create!(
      Discourse.system_user,
      title: ALERT_TITLE,
      raw: body,
      archetype: Archetype.private_message,
      target_group_names: [leadership_grp.name],
      skip_validations: true,
    )
    TopicCustomField.create!(
      topic_id: post.topic_id,
      name: SIG_KEY,
      value: signature,
    )
    puts "[DONE] Sent @leadership alert PM topic_id=#{post.topic_id} (#{base_url}/t/#{post.topic_id})."
  end
end
