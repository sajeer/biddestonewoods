# Safely and silently offboard departed resident(s) when a Biddestone Woods household moves out
# or a rental lease ends. Dry-run by default; pass CONFIRM=1 to apply changes.
#
# Preserves past Q&A posts under the resident's name, clears private Street Number & Contact
# Phone Number fields, cancels pending invites, strips groups & Moderator status, revokes all
# sessions/API keys, and hard-locks the account WITHOUT sending a harsh "suspended" email
# (blocking passwordless 6-digit email-code self-reactivation).
#
# Modes (pass one):
#   1. Single email (also checks & warns if co-residents share the same Street Number):
#      docker exec -i -e EMAIL=resident@example.com app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
#      docker exec -i -e EMAIL=resident@example.com -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
#
#   2. Whole household by Street Number (e.g., STREET_NUMBER="33000"; ADDRESS= also accepted as alias):
#      docker exec -i -e STREET_NUMBER="33000" app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
#      docker exec -i -e STREET_NUMBER="33000" -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
#
#   3. Sync accounts already removed from @residents by a board member in the Web UI:
#      docker exec -i -e SYNC_REMOVED=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
#      docker exec -i -e SYNC_REMOVED=1 -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb

email_arg = ENV["EMAIL"].to_s.strip.downcase
address_arg = (ENV["STREET_NUMBER"].to_s.strip.empty? ? ENV["ADDRESS"] : ENV["STREET_NUMBER"]).to_s.strip
sync_removed = ENV["SYNC_REMOVED"] == "1"
confirm = ENV["CONFIRM"] == "1"

mode_count = [!email_arg.empty?, !address_arg.empty?, sync_removed].count(true)
if mode_count != 1
  abort "ERROR: Specify exactly ONE mode: EMAIL=<email>, STREET_NUMBER=<number>, or SYNC_REMOVED=1."
end

acting_admin = User.where(admin: true).where("id > 0").order(:id).first || Discourse.system_user
addr_field = UserField.where("LOWER(name) IN (?)", ["street number", "street address"]).order(:id).first
phone_field = UserField.find_by("LOWER(name) = ?", "contact phone number")
pii_field_keys = [addr_field, phone_field].compact.map { |f| "user_field_#{f.id}" }

def user_address(user, addr_field)
  return nil unless addr_field
  UserCustomField.find_by(user_id: user.id, name: "user_field_#{addr_field.id}")&.value.to_s.strip
end

# Exact lot normalization — identical to check-duplicate-voters.rb (first run of digits).
def normalize_street_number(val)
  raw = val.to_s.strip
  return "" if raw.empty?
  raw[/\d+/] || raw.downcase.gsub(/\s+/, " ")
end

targets = []
pending_only_emails = []

if !email_arg.empty?
  u = User.find_by_email(email_arg)
  if u
    targets << u
  else
    pending_only_emails << email_arg
  end
elsif !address_arg.empty?
  abort "ERROR: 'Street Number' UserField not found in Discourse." unless addr_field
  target_lot = normalize_street_number(address_arg)
  abort "ERROR: Invalid STREET_NUMBER '#{address_arg}'." if target_lot.empty?
  matched_ids = UserCustomField
    .where(name: "user_field_#{addr_field.id}")
    .pluck(:user_id, :value)
    .select { |_uid, val| normalize_street_number(val) == target_lot }
    .map(&:first)
    .uniq
  targets = User.where(id: matched_ids).where("id > 0").order(:id).to_a
elsif sync_removed
  residents_grp = Group.find_by("LOWER(name) = ?", "residents")
  abort "ERROR: @residents group not found." unless residents_grp
  resident_ids = residents_grp.group_users.pluck(:user_id)
  targets = User
    .where("id > 0")
    .where(admin: false)
    .where.not(id: resident_ids)
    .where("active = true OR suspended_till IS NULL OR suspended_till <= ?", Time.zone.now)
    .order(:id)
    .to_a
end

puts "=== Biddestone Woods Silent Resident Offboarding (#{confirm ? 'APPLY' : 'DRY RUN'}) ==="
puts "Acting admin: #{acting_admin.username} (id=#{acting_admin.id})"
puts "Mode:         #{!email_arg.empty? ? "EMAIL=#{email_arg}" : !address_arg.empty? ? "STREET_NUMBER=#{address_arg}" : 'SYNC_REMOVED=1'}"

# Check for pending invites matching an email with no registered user yet
if pending_only_emails.any?
  pending_only_emails.each do |em|
    invites = Invite
      .where("LOWER(email) = ?", em)
      .where(invalidated_at: nil)
      .where("expires_at > ? AND redemption_count < max_redemptions_allowed", Time.zone.now)
      .to_a
    if invites.empty?
      puts "  [INFO] No Discourse user or active pending invite found for '#{em}'."
    else
      puts "  [PENDING INVITE] #{em}: found #{invites.size} active unredeemed invite(s) -> will invalidate"
      if confirm
        invites.each do |inv|
          inv.update!(invalidated_at: Time.zone.now)
          puts "    [DONE] Invalidated invite id=#{inv.id} for #{em}"
        end
      end
    end
  end
end

if targets.empty?
  puts "No matching resident accounts to offboard."
  exit 0
end

# Safety check: refuse direct EMAIL targeting of Portal Admins; in ADDRESS mode, skip admins with a warning
admin_targets = targets.select(&:admin?)
if admin_targets.any?
  names = admin_targets.map { |u| "#{u.username} (#{u.email})" }.join(", ")
  if !email_arg.empty?
    abort "ERROR: Refusing to offboard Portal Admin account(s) via script: #{names}"
  else
    puts "  [SKIP] Portal Admin account(s) matched address but skipped for safety: #{names}"
    targets = targets.reject(&:admin?)
    if targets.empty?
      puts "No non-admin resident accounts to offboard."
      exit 0
    end
  end
end

# In single EMAIL mode, warn if other active accounts share the exact same normalized Street Number
if !email_arg.empty? && addr_field
  targets.each do |u|
    house_num = normalize_street_number(user_address(u, addr_field))
    next if house_num.empty?
    co_ids = UserCustomField
      .where(name: "user_field_#{addr_field.id}")
      .where.not(user_id: u.id)
      .pluck(:user_id, :value)
      .select { |_uid, val| normalize_street_number(val) == house_num }
      .map(&:first)
      .uniq
    co_users = User.where(id: co_ids).where("id > 0").where(active: true).to_a
    if co_users.any?
      list = co_users.map { |c| "#{c.username} <#{c.email}> (#{user_address(c, addr_field)})" }.join("; ")
      puts "\n[WARN] Co-resident account(s) also match street number #{house_num}: #{list}"
      puts "       Re-run with STREET_NUMBER=\"#{house_num}\" if the entire household moved out.\n"
    end
  end
end

leadership_offboarded = false
managed_groups = %w[household_voters leadership residents]
reason = "Household moved out of Biddestone Woods"

targets.each do |user|
  custom_groups = user.groups.where(automatic: false).pluck(:name)
  user_emails = user.user_emails.pluck(:email).map(&:downcase).uniq
  addr = user_address(user, addr_field)
  was_leadership = custom_groups.include?("leadership") || user.moderator?
  leadership_offboarded ||= was_leadership

  pending_invites = Invite
    .where("LOWER(email) IN (?)", user_emails)
    .where(invalidated_at: nil)
    .where("expires_at > ? AND redemption_count < max_redemptions_allowed", Time.zone.now)
    .to_a

  pii_present = UserCustomField.where(user_id: user.id, name: pii_field_keys).where.not(value: [nil, ""]).count

  puts "\nTarget: #{user.username} (id=#{user.id}, email=#{user.email}, active=#{user.active}, suspended=#{user.suspended?}, moderator=#{user.moderator?})"
  puts "  Street Number:   #{addr.to_s.empty? ? '(blank)' : addr}"
  puts "  Custom groups:   #{custom_groups.empty? ? '(none)' : custom_groups.join(', ')}"
  puts "  Actions:"
  puts "    1. Remove from groups & group ownership: #{managed_groups.select { |g| custom_groups.include?(g) }.join(', ').then { |s| s.empty? ? '(already removed)' : s }}"
  puts "    2. Demote Moderator role" if user.moderator?
  puts "    3. Invalidate #{pending_invites.size} pending invite(s)" if pending_invites.any?
  puts "    4. Clear #{pii_present} private PII field(s) (Street Number / Contact Phone Number)"
  puts "    5. Disable email digests/notifications, revoke sessions & API keys"
  puts "    6. Silently hard-lock account (active=false, suspended_till=+100y, NO email sent; posts preserved)"

  next unless confirm

  # 1. Remove from managed groups (also clears GroupUser owner rows for those groups)
  managed_groups.each do |gname|
    grp = Group.find_by("LOWER(name) = ?", gname)
    if grp && grp.users.exists?(user.id)
      grp.remove(user)
      puts "    [DONE] Removed #{user.username} from @#{grp.name}"
    end
  end

  # 2. Demote Moderator if applicable
  if user.moderator?
    user.update!(moderator: false)
    if StaffActionLogger.instance_methods.include?(:log_revoke_moderation)
      StaffActionLogger.new(acting_admin).log_revoke_moderation(user)
    end
    puts "    [DONE] Revoked Moderator status from #{user.username}"
  end

  # 3. Cancel any pending invites
  pending_invites.each do |inv|
    inv.update!(invalidated_at: Time.zone.now)
    puts "    [DONE] Invalidated pending invite id=#{inv.id}"
  end

  # 4. Clear private Street Number & Contact Phone Number fields
  if pii_field_keys.any?
    cleared = UserCustomField.where(user_id: user.id, name: pii_field_keys).delete_all
    puts "    [DONE] Cleared #{cleared} private contact UserCustomField record(s)"
  end

  # 5. Silence all email notifications & revoke active sessions / API keys
  if (opt = user.user_option)
    opt_updates = {}
    opt_updates[:email_digests] = false if opt.respond_to?(:email_digests=)
    opt_updates[:mailing_list_mode] = false if opt.respond_to?(:mailing_list_mode=)
    if defined?(UserOption.email_level_types) && UserOption.email_level_types[:never]
      opt_updates[:email_level] = UserOption.email_level_types[:never] if opt.respond_to?(:email_level=)
      opt_updates[:email_messages_level] = UserOption.email_level_types[:never] if opt.respond_to?(:email_messages_level=)
    end
    opt.update!(opt_updates) unless opt_updates.empty?
  end
  user.user_auth_tokens.destroy_all if user.respond_to?(:user_auth_tokens)
  user.api_keys.destroy_all if user.respond_to?(:api_keys)

  # 6. Silent hard-lock (direct update + staff audit log — sends ZERO automated email, blocks email-code login)
  user.update!(
    active: false,
    suspended_at: Time.zone.now,
    suspended_till: 100.years.from_now,
  )
  StaffActionLogger.new(acting_admin).log_user_suspend(user, reason)
  puts "    [DONE] Silently locked #{user.username} (active=false, suspended_till=+100y, 0 emails sent, sessions revoked)."
end

if !confirm
  puts "\nDry run complete — zero changes made. Re-run with -e CONFIRM=1 to apply."
else
  puts "\n=== Offboarding Complete ==="
  puts "Reminders:"
  puts "  - If this was a home sale, invite the incoming homeowner(s) via Profile -> Invites (/my/invited)"
  puts "    and assign exactly 1 account for this lot to @household_voters."
  puts "  - If this was a rental tenant move-out, confirm the lot owner still holds @household_voters."
end

if leadership_offboarded
  puts "\n=== OFFICER OFFBOARDING CHECKLIST (@leadership / Moderator detected) ==="
  puts "  [ ] Update Cloudflare Email Routing (president@/secretary@/treasurer@/board@) in infra/cloudflare/terraform.tfvars & run tofu apply"
  puts "  [ ] Revoke GitHub repository / Pages CMS collaborator access (if granted)"
  puts "  [ ] If this person was a backup Portal Admin, rotate Cloudflare Access OTP & shared HOA vault credentials"
end
