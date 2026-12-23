# Idempotent CSV pre-authorization helper for Biddestone Woods Discourse.
# Creates strictly email-bound invites (max_redemptions_allowed = 1) for each pre-authorized
# resident email address and assigns the requested groups (always ensuring @residents).
#
# CSV format (same as portal/invites.csv.example — header row optional):
#   email,groups
#   jane.doe@example.com,residents;household_voters
#   john.doe@example.com,residents
#   board.member@example.com,residents;household_voters;leadership
#
# Usage (from WSL 2 Ubuntu or Linux):
#   # 1. Copy CSV file into the container:
#   docker cp ~/biddestone-woods/portal/invites.local.csv app:/tmp/invites.local.csv
#
#   # 2. Preview first (no invites created or emails sent):
#   docker exec -i -e CSV_PATH=/tmp/invites.local.csv -e DRY_RUN=1 app rails runner - < ~/biddestone-woods/portal/scripts/authorize-emails.rb
#
#   # 3. Optional — create invites without sending email yet (inspect links first):
#   docker exec -i -e CSV_PATH=/tmp/invites.local.csv -e SKIP_EMAIL=1 app rails runner - < ~/biddestone-woods/portal/scripts/authorize-emails.rb
#
#   # 4. Apply live and send invitation emails:
#   docker exec -i -e CSV_PATH=/tmp/invites.local.csv app rails runner - < ~/biddestone-woods/portal/scripts/authorize-emails.rb
#
#   # 5. Clean up temporary CSV inside the container:
#   docker exec app rm -f /tmp/invites.local.csv

require "csv"

csv_path = ENV["CSV_PATH"]
if csv_path.to_s.strip.empty? || !File.exist?(csv_path)
  abort "ERROR: Set CSV_PATH to a valid CSV file inside the container (e.g., CSV_PATH=/tmp/invites.local.csv)."
end

dry_run = ENV["DRY_RUN"] == "1"
skip_email = ENV["SKIP_EMAIL"] == "1"

inviter = User.where(admin: true).where("id > 0").order(:id).first
abort "ERROR: No active human admin user found to issue invites." unless inviter

puts "=== Biddestone Woods Email Pre-Authorization (#{dry_run ? 'DRY RUN' : 'APPLY'}#{skip_email ? ' | SKIP_EMAIL' : ''}) ==="
puts "Inviter: #{inviter.username} (id=#{inviter.id})"
puts "Source:  #{csv_path}"

known_groups = Group.where(name: %w[residents household_voters leadership]).index_by(&:name)
abort "ERROR: Required group @residents not found. Run configure-biddestone.rb first." unless known_groups["residents"]

created = 0
skipped = 0
errors = 0

CSV.foreach(csv_path, headers: false) do |row|
  next if row.nil? || row.compact.empty?
  raw_email = row[0].to_s.strip
  next if raw_email.empty? || raw_email.start_with?("#")
  next if raw_email.downcase == "email"

  email = raw_email.downcase
  unless email.match?(/\A[^@\s]+@[^@\s]+\.[^@\s]+\z/)
    puts "  [ERROR] Invalid email format: #{raw_email.inspect}"
    errors += 1
    next
  end

  requested_names = row[1].to_s.split(/[;|,]/).map { |g| g.strip.downcase }.reject(&:empty?)
  requested_names << "residents" unless requested_names.include?("residents")

  unknown = requested_names - known_groups.keys
  if unknown.any?
    puts "  [ERROR] #{email}: unknown group(s) #{unknown.join(', ')} — allowed: #{known_groups.keys.join(', ')}"
    errors += 1
    next
  end

  if User.find_by_email(email)
    puts "  [SKIP] #{email}: already has an active/registered account"
    skipped += 1
    next
  end

  existing_invite =
    Invite
      .where(email: email, invalidated_at: nil)
      .where("expires_at > ? AND redemption_count < max_redemptions_allowed", Time.zone.now)
      .first
  if existing_invite
    puts "  [SKIP] #{email}: active email-bound invite already exists (expires #{existing_invite.expires_at.strftime('%Y-%m-%d')})"
    skipped += 1
    next
  end

  group_ids = requested_names.uniq.map { |n| known_groups[n].id }

  if dry_run
    puts "  [WOULD AUTHORIZE] #{email} -> groups=[#{requested_names.uniq.join(', ')}]"
    created += 1
  else
    invite = Invite.generate(
      inviter,
      email: email,
      group_ids: group_ids,
      max_redemptions_allowed: 1,
      skip_email: skip_email,
    )
    puts "  [AUTHORIZED] #{email} -> groups=[#{requested_names.uniq.join(', ')}] (invite_id=#{invite.id}, emailed=#{!skip_email})"
    created += 1
  end
end

puts "=== Summary: #{dry_run ? 'would authorize' : 'authorized'}=#{created}, skipped=#{skipped}, errors=#{errors} ==="
exit(1) if errors > 0
