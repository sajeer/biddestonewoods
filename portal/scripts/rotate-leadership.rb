# Rotate Biddestone Woods HOA Board leadership roles after an annual election.
# Dry-run by default; pass CONFIRM=1 to apply changes.
#
# Supports a 1-2 week transition overlap (run ADD_EMAILS right after the election, then
# REMOVE_EMAILS after handoff) OR a single-step swap passing both ADD_EMAILS and REMOVE_EMAILS.
#
# What it manages:
#   - Incoming officers (ADD_EMAILS):
#       * Adds to @leadership and @residents
#       * Grants Group Owner on @residents (and @household_voters if already a voter — preserves 1-vote-per-lot)
#       * Grants Discourse Moderator status (pin topics, close polls, moderate Q&A)
#   - Outgoing officers (REMOVE_EMAILS):
#       * Removes from @leadership
#       * Revokes Group Owner on @residents and @household_voters (KEEPS them as normal @residents / @household_voters!)
#       * Revokes Discourse Moderator status
#       * Refuses to strip Portal Admin (admin=true) automatically so 2-admin continuity is never broken
#
# Usage (from WSL 2 Ubuntu or Linux):
#   # Step 1 (Election night — add incoming officers for 1-2 week overlap):
#   docker exec -i -e ADD_EMAILS="new.pres@example.com" app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb
#   docker exec -i -e ADD_EMAILS="new.pres@example.com" -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb
#
#   # Step 2 (After handoff — remove outgoing officers from @leadership & Moderator):
#   docker exec -i -e REMOVE_EMAILS="old.pres@example.com" app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb
#   docker exec -i -e REMOVE_EMAILS="old.pres@example.com" -e CONFIRM=1 app rails runner - < ~/biddestone-woods/portal/scripts/rotate-leadership.rb

def parse_emails(raw)
  raw.to_s.split(/[;,\s]+/).map { |e| e.strip.downcase }.reject(&:empty?).uniq
end

add_emails = parse_emails(ENV["ADD_EMAILS"])
remove_emails = parse_emails(ENV["REMOVE_EMAILS"])
confirm = ENV["CONFIRM"] == "1"

if add_emails.empty? && remove_emails.empty?
  abort "ERROR: Set ADD_EMAILS and/or REMOVE_EMAILS (comma-separated resident email addresses)."
end

overlap = add_emails & remove_emails
if overlap.any?
  abort "ERROR: Same email(s) listed in both ADD_EMAILS and REMOVE_EMAILS: #{overlap.join(', ')}"
end

acting_admin = User.where(admin: true).where("id > 0").order(:id).first || Discourse.system_user
leadership_grp = Group.find_by("LOWER(name) = ?", "leadership")
residents_grp = Group.find_by("LOWER(name) = ?", "residents")
voters_grp = Group.find_by("LOWER(name) = ?", "household_voters")

abort "ERROR: Required groups (@leadership, @residents, @household_voters) not found. Run configure-biddestone.rb first." unless leadership_grp && residents_grp && voters_grp

puts "=== Biddestone Woods Board Leadership Rotation (#{confirm ? 'APPLY' : 'DRY RUN'}) ==="
puts "Acting admin: #{acting_admin.username} (id=#{acting_admin.id})"

errors = 0

if add_emails.any?
  puts "\n--- Incoming Board Officers (ADD) ---"
  add_emails.each do |em|
    user = User.find_by_email(em)
    unless user
      puts "  [ERROR] #{em}: no Discourse account found — invite them first via Profile -> Invites (/my/invited)."
      errors += 1
      next
    end
    if user.suspended? || !user.active
      puts "  [ERROR] #{em} (#{user.username}): account is inactive or suspended — reactivate first."
      errors += 1
      next
    end

    puts "  Officer: #{user.username} <#{em}> (id=#{user.id}, moderator=#{user.moderator?})"
    if leadership_grp.users.exists?(user.id)
      puts "    [OK] Already in @leadership"
    else
      puts "    [ADD] Add to @leadership"
      leadership_grp.add(user) if confirm
    end

    if residents_grp.users.exists?(user.id) && GroupUser.find_by(group_id: residents_grp.id, user_id: user.id)&.owner?
      puts "    [OK] Already Group Owner of @residents"
    else
      puts "    [OWNER] Grant Group Owner on @residents"
      residents_grp.add_owner(user) if confirm
    end

    vgu = GroupUser.find_by(group_id: voters_grp.id, user_id: user.id)
    if vgu.nil?
      puts "    [INFO] Not in @household_voters — skipped Group Owner on @household_voters to preserve 1-vote-per-lot"
    elsif vgu.owner?
      puts "    [OK] Already Group Owner of @household_voters"
    else
      puts "    [OWNER] Grant Group Owner on @household_voters"
      vgu.update!(owner: true) if confirm
    end

    if user.moderator?
      puts "    [OK] Already a Discourse Moderator"
    else
      puts "    [MOD] Grant Discourse Moderator status"
      if confirm
        user.update!(moderator: true)
        if StaffActionLogger.instance_methods.include?(:log_grant_moderation)
          StaffActionLogger.new(acting_admin).log_grant_moderation(user)
        end
      end
    end
  end
end

if remove_emails.any?
  puts "\n--- Outgoing Board Officers (REMOVE — keeps @residents & @household_voters) ---"
  remove_emails.each do |em|
    user = User.find_by_email(em)
    unless user
      puts "  [ERROR] #{em}: no Discourse account found."
      errors += 1
      next
    end

    puts "  Officer: #{user.username} <#{em}> (id=#{user.id}, admin=#{user.admin?}, moderator=#{user.moderator?})"
    if user.admin?
      puts "    [WARN] #{user.username} is a Portal Admin (admin=true) — Portal Admin status is NOT changed by this script (SPEC.md 2-admin rule)."
    end

    if leadership_grp.users.exists?(user.id)
      puts "    [REMOVE] Remove from @leadership"
      leadership_grp.remove(user) if confirm
    else
      puts "    [OK] Not in @leadership"
    end

    [residents_grp, voters_grp].each do |grp|
      gu = GroupUser.find_by(group_id: grp.id, user_id: user.id)
      if gu&.owner?
        puts "    [DEMOTE OWNER] Revoke Group Owner on @#{grp.name} (keeps regular membership)"
        gu.update!(owner: false) if confirm
      end
    end

    if user.moderator?
      puts "    [DEMOTE MOD] Revoke Discourse Moderator status"
      if confirm
        user.update!(moderator: false)
        if StaffActionLogger.instance_methods.include?(:log_revoke_moderation)
          StaffActionLogger.new(acting_admin).log_revoke_moderation(user)
        end
      end
    else
      puts "    [OK] Not a Moderator"
    end
  end
end

puts "\n=== External Annual Board Handoff Checklist ==="
puts "  1. Cloudflare Email Routing (president@, secretary@, treasurer@, board@biddestonewoods.us):"
puts "     - Add & verify new officer personal email(s): cf email-routing addresses create --email <new-email>"
puts "     - Ask new officer(s) to click 'Verify email address' in Cloudflare's email"
puts "     - Update infra/cloudflare/terraform.tfvars and run: tofu plan && tofu apply"
puts "  2. Public Website Editing (Pages CMS / GitHub — opt-in only):"
puts "     - Revoke outgoing officer's GitHub collaborator access on sajeer/biddestonewoods (if granted)"
puts "     - Invite incoming officer(s) who want to edit biddestonewoods.us via Pages CMS"
puts "  3. Community Announcement & Continuity:"
puts "     - Post the new board roster & officer roles in Leadership Updates"
puts "     - Keep official board history & templates in Leadership Drafts / Leadership Updates"

if !confirm
  puts "\nDry run complete (errors=#{errors}) — zero changes made. Re-run with -e CONFIRM=1 to apply."
else
  puts "\n=== Rotation Complete (errors=#{errors}) ==="
end

exit(1) if errors > 0
