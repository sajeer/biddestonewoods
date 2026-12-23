# Safely offboard a departed resident account when a Biddestone Woods household moves out.
# Dry-run by default; pass CONFIRM=1 to apply changes.
#
# Usage (from WSL 2 Ubuntu or Linux):
#   # Preview first:
#   docker exec -i -e EMAIL=resident@example.com app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb
#
#   # Execute:
#   docker exec -i -e EMAIL=resident@example.com -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/offboard-resident.rb

email = ENV["EMAIL"].to_s.strip.downcase
confirm = ENV["CONFIRM"] == "1"

if email.empty?
  abort "ERROR: Set EMAIL=<resident-email> environment variable."
end

user = User.find_by_email(email)
abort "ERROR: No Discourse user found with email '#{email}'." unless user

if user.admin?
  abort "ERROR: Refusing to offboard an admin account (#{user.username}) via script."
end

acting_admin = User.where(admin: true).where("id > 0").order(:id).first || Discourse.system_user
user_groups = user.groups.where(automatic: false).pluck(:name)

puts "=== Offboard Resident (#{confirm ? 'APPLY' : 'DRY RUN'}) ==="
puts "User:          #{user.username} (id=#{user.id}, active=#{user.active}, suspended=#{user.suspended?})"
puts "Custom groups: #{user_groups.empty? ? '(none)' : user_groups.join(', ')}"
puts "Actions:"
puts "  1. Remove from custom groups: #{%w[household_voters leadership residents].select { |g| user_groups.include?(g) }.join(', ')}"
puts "  2. Suspend account indefinitely (reason: 'Household moved out of Biddestone Woods') and log out active sessions"

unless confirm
  puts "\nDry run complete. Re-run with -e CONFIRM=1 to apply."
  exit 0
end

%w[household_voters leadership residents].each do |gname|
  grp = Group.find_by("LOWER(name) = ?", gname)
  if grp && grp.users.exists?(user.id)
    grp.remove(user)
    puts "  [DONE] Removed #{user.username} from @#{grp.name}"
  end
end

UserSuspender.new(
  user,
  suspended_till: 100.years.from_now,
  reason: "Household moved out of Biddestone Woods",
  by_user: acting_admin
).suspend

user.user_auth_tokens.destroy_all
puts "  [DONE] Suspended #{user.username} and revoked active sessions."
puts "\nReminder: Invite the new homeowner(s) and assign 1 account for this lot to @household_voters."
