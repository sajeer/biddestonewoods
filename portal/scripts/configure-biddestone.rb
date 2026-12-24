# Idempotent Phase 5 configurator for Biddestone Woods Discourse (community.biddestonewoods.us).
# Applies portal/settings.md: site settings, 3 custom groups, 5 categories, Solved, and Newsletters.
#
# Usage (from WSL 2 Ubuntu or Linux):
#   # Preview first (no changes written):
#   docker exec -i -e DRY_RUN=1 app rails runner - < ~/biddestone-woods/portal/scripts/configure-biddestone.rb
#
#   # Apply live:
#   docker exec -i app rails runner - < ~/biddestone-woods/portal/scripts/configure-biddestone.rb

dry_run = ENV["DRY_RUN"] == "1"
puts "=== Biddestone Woods Discourse Configurator (#{dry_run ? 'DRY RUN' : 'APPLY'}) ==="

admin_user = User.where(admin: true).where("id > 0").order(:id).first || Discourse.system_user
puts "Acting user: #{admin_user.username} (id=#{admin_user.id})"

# 1. Core Site Settings (SPEC.md Sections 5.6, 5.7, 5.8, 5.9, 7.1)
desired_settings = {
  title: "Biddestone Woods",
  email_site_title: "Biddestone Woods",
  short_site_description: "Biddestone Woods Residents Portal",
  site_description: "Private resident portal for the households of Biddestone Woods.",
  contact_email: "board@biddestonewoods.us",
  company_name: "Biddestone Woods HOA",
  discourse_narrative_bot_enabled: false,
  login_required: true,
  invite_only: true,
  allow_new_registrations: true, # Required for invite redemption; invite_only blocks public sign-up
  email_editable: false,         # Prevents residents from changing to an unauthorized email
  enable_local_logins_via_email: true,
  must_approve_users: false,
  max_invites_per_day: 0,
  invite_link_max_redemptions_limit: 1,
  invite_link_max_redemptions_limit_users: 1,
  hide_user_profiles_from_public: true,
  allow_index_in_robots_txt: false,
  strip_image_metadata: true,
  max_image_size_kb: 10240,
  allow_uncategorized_topics: false,
  navigation_menu: "sidebar",
  fixed_category_positions: true,
  poll_enabled: true,
  solved_enabled: true,
  backup_frequency: 1,
  maximum_backups: 14,
  backup_with_uploads: true,
  default_email_digest_frequency: 10080, # weekly (minutes)
}

missing_settings = []
failed_settings = []
puts "\n--- 1. Site Settings ---"
desired_settings.each do |key, target_val|
  unless SiteSetting.respond_to?(key)
    puts "  [MISSING] SiteSetting.#{key} does not exist in this Discourse version — skipped (SPEC.md Rule 8)"
    missing_settings << key
    next
  end
  current_val = SiteSetting.public_send(key)
  if current_val.to_s == target_val.to_s
    puts "  [OK] #{key} = #{current_val.inspect}"
  else
    puts "  [SET] #{key}: #{current_val.inspect} -> #{target_val.inspect}"
    unless dry_run
      begin
        SiteSetting.public_send("#{key}=", target_val)
      rescue Discourse::InvalidParameters, ActiveRecord::RecordInvalid => e
        puts "  [WARN] Could not set #{key}=#{target_val.inspect}: #{e.message} — skipped"
        failed_settings << "#{key} (#{e.message})"
      end
    end
  end
end

# Ensure authorized_extensions includes common photo & PDF formats
if SiteSetting.respond_to?(:authorized_extensions)
  required_exts = %w[jpg jpeg png gif heic webp pdf]
  current_exts = SiteSetting.authorized_extensions.to_s.split("|").map(&:strip).reject(&:empty?)
  merged_exts = (current_exts + required_exts).uniq
  if merged_exts.sort == current_exts.sort
    puts "  [OK] authorized_extensions already includes #{required_exts.join('|')}"
  else
    new_val = merged_exts.join("|")
    puts "  [SET] authorized_extensions -> #{new_val}"
    SiteSetting.authorized_extensions = new_val unless dry_run
  end
end

# 2. Custom Groups (must exist before bulk invites)
puts "\n--- 2. Custom Groups ---"
group_specs = [
  {
    name: "leadership",
    full_name: "Leadership Team",
    bio_raw: "Biddestone Woods HOA Board members.",
    visibility_level: Group.visibility_levels[:logged_on_users],
    members_visibility_level: Group.visibility_levels[:logged_on_users],
    mentionable_level: Group::ALIAS_LEVELS[:everyone],
    messageable_level: Group::ALIAS_LEVELS[:everyone],
  },
  {
    name: "household_voters",
    full_name: "Household Voters",
    bio_raw: "One designated adult voter per Biddestone Woods lot for official 1-vote-per-household polls.",
    visibility_level: Group.visibility_levels[:logged_on_users],
    members_visibility_level: Group.visibility_levels[:staff],
    mentionable_level: Group::ALIAS_LEVELS[:mods_and_admins],
    messageable_level: Group::ALIAS_LEVELS[:mods_and_admins],
  },
  {
    name: "residents",
    full_name: "Residents",
    bio_raw: "All verified Biddestone Woods household members.",
    visibility_level: Group.visibility_levels[:members],
    members_visibility_level: Group.visibility_levels[:members],
    mentionable_level: Group::ALIAS_LEVELS[:mods_and_admins],
    messageable_level: Group::ALIAS_LEVELS[:mods_and_admins],
  },
]

groups = {}
group_specs.each do |spec|
  desired_attrs = {
    full_name: spec[:full_name],
    bio_raw: spec[:bio_raw],
    visibility_level: spec[:visibility_level],
    members_visibility_level: spec[:members_visibility_level],
    mentionable_level: spec[:mentionable_level],
    messageable_level: spec[:messageable_level],
    public_admission: false,
    public_exit: false,
    allow_membership_requests: false,
  }
  grp = Group.find_by("LOWER(name) = ?", spec[:name].downcase)
  if grp
    changes = desired_attrs.select { |attr, val| grp.public_send(attr) != val }
    if changes.empty?
      puts "  [OK] Group @#{grp.name} exists (id=#{grp.id}, members=#{grp.user_count})"
    else
      puts "  [UPDATE] Group @#{grp.name} (id=#{grp.id}): #{changes.keys.join(', ')}"
      grp.update!(desired_attrs) unless dry_run
    end
  else
    puts "  [CREATE] Group @#{spec[:name]} (#{spec[:full_name]})"
    unless dry_run
      grp = Group.create!(desired_attrs.merge(name: spec[:name]))
    end
  end
  groups[spec[:name]] = grp
end

# Scope invite creation & Solved authority to Admins (1), Moderators (2), and @leadership
if (leadership_grp = groups["leadership"])
  group_list_val = "1|2|#{leadership_grp.id}"
  %i[invite_allowed_groups accept_all_solutions_allowed_groups].each do |setting_key|
    if SiteSetting.respond_to?(setting_key)
      cur = SiteSetting.public_send(setting_key).to_s
      if cur == group_list_val
        puts "  [OK] #{setting_key} = #{cur.inspect}"
      else
        puts "  [SET] #{setting_key}: #{cur.inspect} -> #{group_list_val.inspect}"
        SiteSetting.public_send("#{setting_key}=", group_list_val) unless dry_run
      end
    else
      puts "  [MISSING] SiteSetting.#{setting_key} not found — skipped"
      missing_settings << setting_key
    end
  end
end

# Ensure existing human admin users are members of @leadership and @residents
if !dry_run
  User.where(admin: true).where("id > 0").find_each do |adm|
    %w[leadership residents].each do |gname|
      grp = groups[gname]
      next unless grp
      unless grp.users.exists?(id: adm.id)
        grp.add(adm)
        puts "  [ADD] Added admin '#{adm.username}' to @#{gname}"
      end
    end
  end
end

# Ensure all @leadership members are Group Owners of @residents (and @household_voters if already a voter)
# so board members can immediately remove departing residents/tenants in the Web UI without /admin access.
if (leadership_grp = groups["leadership"])
  residents_grp = groups["residents"]
  voters_grp = groups["household_voters"]
  leadership_grp.users.find_each do |leader|
    if residents_grp
      gu = GroupUser.find_by(group_id: residents_grp.id, user_id: leader.id)
      if gu&.owner?
        puts "  [OK] #{leader.username} is Group Owner of @residents"
      else
        puts "  [OWNER] Granting #{leader.username} Group Owner on @residents"
        residents_grp.add_owner(leader) unless dry_run
      end
    end

    if voters_grp
      vgu = GroupUser.find_by(group_id: voters_grp.id, user_id: leader.id)
      if vgu.nil?
        puts "  [INFO] #{leader.username} is not in @household_voters — skipped Group Owner to preserve 1-vote-per-lot"
      elsif vgu.owner?
        puts "  [OK] #{leader.username} is Group Owner of @household_voters"
      else
        puts "  [OWNER] Granting #{leader.username} Group Owner on @household_voters"
        vgu.update!(owner: true) unless dry_run
      end
    end
  end
end

# 3. Categories & Permissions
puts "\n--- 3. Categories ---"
FULL   = CategoryGroup.permission_types[:full]
REPLY  = CategoryGroup.permission_types[:create_post]
SEE    = CategoryGroup.permission_types[:readonly]

category_specs = [
  {
    name: "Leadership Updates",
    slug: "leadership-updates",
    color: "1F3B2D",
    text_color: "FFFFFF",
    description: "Official neighborhood notices, maintenance schedules, and event recaps with photo galleries.",
    perms: { "leadership" => FULL, "residents" => REPLY },
    solved: false,
  },
  {
    name: "Newsletters",
    slug: "newsletters",
    color: "2E5E3F",
    text_color: "FFFFFF",
    description: "Formal HOA newsletters — permanently archived here and emailed automatically to all residents.",
    perms: { "leadership" => FULL, "residents" => SEE },
    solved: false,
  },
  {
    name: "Community Q&A",
    slug: "community-qa",
    color: "3A6B5C",
    text_color: "FFFFFF",
    description: "Resident questions, vendor recommendations, lost & found, and HOA inquiries.",
    perms: { "leadership" => FULL, "residents" => FULL },
    solved: true,
  },
  {
    name: "Neighborhood Polls",
    slug: "neighborhood-polls",
    color: "B58416",
    text_color: "FFFFFF",
    description: "Official 1-vote-per-household polls (@household_voters) and informal community polls.",
    perms: { "leadership" => FULL, "residents" => REPLY },
    solved: false,
  },
  {
    name: "Events and Gatherings",
    slug: "events-and-gatherings",
    color: "4F7A4D",
    text_color: "FFFFFF",
    description: "Block parties, garage sales, walking groups, and neighbor-organized social gatherings.",
    perms: { "leadership" => FULL, "residents" => FULL },
    solved: false,
  },
  {
    name: "Neighborhood Alerts",
    slug: "neighborhood-alerts",
    color: "A64B2A",
    text_color: "FFFFFF",
    description: "Non-emergency notices such as power outages, road closures, loose pets, or suspicious activity already reported to police. For any emergency, always call 911 first.",
    perms: { "leadership" => FULL, "residents" => FULL },
    solved: false,
  },
  {
    name: "Leadership Drafts",
    slug: "leadership-drafts",
    color: "55604F",
    text_color: "FFFFFF",
    description: "Private board drafting space (hidden from residents). Move finalized newsletters to Newsletters to publish & email.",
    perms: { "leadership" => FULL },
    solved: false,
  },
]

categories = {}
category_specs.each_with_index do |spec, idx|
  cat = Category.find_by(slug: spec[:slug]) || Category.find_by(name: spec[:name])
  if cat
    puts "  [OK] Category '#{cat.name}' exists (id=#{cat.id}, slug=#{cat.slug})"
  else
    puts "  [CREATE] Category '#{spec[:name]}' (slug=#{spec[:slug]})"
    unless dry_run
      cat = Category.create!(
        name: spec[:name],
        slug: spec[:slug],
        color: spec[:color],
        text_color: spec[:text_color],
        user: admin_user,
        description: spec[:description],
      )
    end
  end

  if cat && !dry_run
    perm_map = {}
    spec[:perms].each do |gname, level|
      perm_map[gname] = level if groups[gname]
    end
    cat.set_permissions(perm_map)
    cat.position = idx + 1
    if spec[:solved]
      cat.custom_fields["enable_accepted_answers"] = "true"
      cat.save_custom_fields(true)
    end
    cat.save!
    puts "    -> Position=#{cat.position} | Permissions applied: #{perm_map.inspect}#{spec[:solved] ? ' | Solved: enabled' : ''}"
  elsif dry_run
    puts "    -> Would set position=#{idx + 1} | permissions: #{spec[:perms].inspect}#{spec[:solved] ? ' | Solved: enabled' : ''}"
  end
  categories[spec[:slug]] = cat
end

# Configure default pre-seeded Discourse categories:
# Note: Discourse forbids editing security permissions on pre-seeded categories.
# - Keep Site Feedback open (site-wide login_required already restricts it to residents)
# - Move any welcome topic out of pre-seeded General into Leadership Updates, then delete General
if (feedback_cat = Category.find_by(slug: "site-feedback"))
  puts "  [OK] Keeping pre-seeded 'Site Feedback' (id=#{feedback_cat.id}) open to signed-in residents"
  unless dry_run
    desired_desc = "Questions, suggestions, or issues with using the Biddestone Woods portal itself."
    feedback_cat.update_columns(description: desired_desc, position: category_specs.length + 1)
  end
end

if (staff_cat = Category.find_by(slug: "staff"))
  unless dry_run
    staff_cat.update_columns(position: category_specs.length + 2)
  end
end

# Populate default sidebar navigation menu with all HOA categories (+ Site Feedback) in order
sidebar_slugs = %w[
  leadership-updates
  newsletters
  community-qa
  neighborhood-polls
  events-and-gatherings
  neighborhood-alerts
  leadership-drafts
  site-feedback
]
sidebar_cat_ids = sidebar_slugs.filter_map { |slug| (categories[slug] || Category.find_by(slug: slug))&.id }
if SiteSetting.respond_to?(:default_navigation_menu_categories) && sidebar_cat_ids.any?
  target_sidebar_str = sidebar_cat_ids.join("|")
  if SiteSetting.default_navigation_menu_categories.to_s == target_sidebar_str
    puts "  [OK] default_navigation_menu_categories = #{target_sidebar_str.inspect}"
  else
    puts "  [SET] default_navigation_menu_categories: #{SiteSetting.default_navigation_menu_categories.inspect} -> #{target_sidebar_str.inspect}"
    SiteSetting.default_navigation_menu_categories = target_sidebar_str unless dry_run
  end

  # Backfill existing users whose sidebar categories haven't been customized away from pre-seeded defaults
  if !dry_run && defined?(SidebarSectionLink)
    User.where("id > 0").find_each do |u|
      existing_ids = SidebarSectionLink.where(user_id: u.id, linkable_type: "Category").pluck(:linkable_id)
      next unless existing_ids.empty? || (existing_ids - [1, 2, 3]).empty?
      SidebarSectionLink.where(user_id: u.id, linkable_type: "Category").delete_all
      sidebar_cat_ids.each do |cid|
        SidebarSectionLink.create!(user_id: u.id, linkable_type: "Category", linkable_id: cid)
      end
      puts "  [SYNC] Updated sidebar categories for user '#{u.username}' -> #{sidebar_cat_ids.inspect}"
    end
  end
end

if (general_cat = Category.find_by(slug: "general"))
  updates_cat = categories["leadership-updates"]
  non_about_topics = Topic.where(category_id: general_cat.id).where.not(id: general_cat.topic_id)
  if non_about_topics.any? && updates_cat
    puts "  [MOVE] Moving #{non_about_topics.count} topic(s) from pre-seeded 'General' -> 'Leadership Updates'"
    unless dry_run
      non_about_topics.find_each do |t|
        t.change_category_to_id(updates_cat.id)
      end
    end
  end
  remaining = dry_run ? 0 : Topic.where(category_id: general_cat.id).where.not(id: general_cat.topic_id).count
  if remaining == 0
    puts "  [DELETE] Removing pre-seeded 'General' category (id=#{general_cat.id})"
    unless dry_run
      general_cat.reload
      general_cat.destroy!
    end
  else
    puts "  [KEEP] Pre-seeded 'General' still has #{remaining} topic(s) — skipped deletion"
  end
end

# 4. Community-Branded Email Subject Overrides & System Sender Name
puts "\n--- 4. Email Subject Overrides & System Branding ---"
sys_user = User.find_by(id: -1)
if sys_user
  if sys_user.name == "Biddestone Woods"
    puts "  [OK] system user display name = \"Biddestone Woods\""
  else
    puts "  [SET] system user display name: #{sys_user.name.inspect} -> \"Biddestone Woods\""
    sys_user.update!(name: "Biddestone Woods") unless dry_run
  end
end

email_overrides = {
  "email_login_code_mailer.subject_template" => "%{code} is your Biddestone Woods login code",
  "password_reset_code_mailer.subject_template" => "%{code} is your Biddestone Woods password reset code",
  "session_confirmation_code_mailer.subject_template" => "%{code} is your Biddestone Woods confirmation code",
  "user_notifications.email_login.subject_template_improved" => "Log in to Biddestone Woods",
  "invite_forum_mailer.subject_template" => "%{inviter_name} invited you to join Biddestone Woods",
  "invite_mailer.subject_template" => "%{inviter_name} invited you to '%{topic_title}' on Biddestone Woods",
}
email_overrides.each do |override_key, override_val|
  existing_override = TranslationOverride.find_by(locale: "en", translation_key: override_key)
  if existing_override&.value == override_val
    puts "  [OK] #{override_key} = #{override_val.inspect}"
  else
    puts "  [SET] #{override_key} -> #{override_val.inspect}"
    unless dry_run
      ov = TranslationOverride.upsert!("en", override_key, override_val)
      if ov.respond_to?(:errors) && ov.errors.any?
        puts "  [WARN] #{override_key}: #{ov.errors.full_messages.join(', ')}"
      end
    end
  end
end

# 5. Default Watching First Post -> Newsletters (Dual-Channel Email Broadcast)
puts "\n--- 5. Newsletter Auto-Email Subscription ---"
if SiteSetting.respond_to?(:default_categories_watching_first_post)
  newsletters = categories["newsletters"]
  if newsletters
    current_ids = SiteSetting.default_categories_watching_first_post.to_s.split("|").reject(&:empty?)
    if current_ids.include?(newsletters.id.to_s)
      puts "  [OK] default_categories_watching_first_post already includes Newsletters (id=#{newsletters.id})"
    else
      updated = (current_ids + [newsletters.id.to_s]).uniq.join("|")
      puts "  [SET] default_categories_watching_first_post -> #{updated} (Newsletters)"
      SiteSetting.default_categories_watching_first_post = updated unless dry_run
    end
  else
    puts "  [INFO] Newsletters category not yet created (dry run); will add its ID when applied."
  end
else
  puts "  [MISSING] SiteSetting.default_categories_watching_first_post not found — skipped"
  missing_settings << :default_categories_watching_first_post
end

# 6. Required First-Login Profile Fields (Street Number & Contact Phone Number — Board/Staff-only)
puts "\n--- 6. Required First-Login Profile Fields ---"
required_fields = [
  {
    name: "Street Number",
    legacy_names: ["Street Address"],
    description: "Your Biddestone Lane street number (e.g., 33000). Visible to HOA board & admins only.",
    position: 1,
  },
  {
    name: "Contact Phone Number",
    legacy_names: [],
    description: "Primary phone number for HOA contact. Visible to HOA board & admins only.",
    position: 2,
  },
]

required_fields.each do |spec|
  desired_uf = {
    name: spec[:name],
    field_type: "text",
    description: spec[:description],
    requirement: "for_all_users",
    show_on_signup: true,
    editable: true,
    show_on_profile: false,
    show_on_user_card: false,
    searchable: false,
    position: spec[:position],
  }
  lookup_names = ([spec[:name]] + Array(spec[:legacy_names])).map(&:downcase)
  uf = UserField.where("LOWER(name) IN (?)", lookup_names).order(:id).first
  if uf
    needs_update =
      uf.name != desired_uf[:name] ||
      uf.field_type != desired_uf[:field_type] ||
      uf.description != desired_uf[:description] ||
      uf.requirement != desired_uf[:requirement] ||
      uf.show_on_signup != desired_uf[:show_on_signup] ||
      uf.editable != desired_uf[:editable] ||
      uf.show_on_profile != desired_uf[:show_on_profile] ||
      uf.show_on_user_card != desired_uf[:show_on_user_card] ||
      uf.searchable != desired_uf[:searchable] ||
      uf.position != desired_uf[:position]
    if needs_update
      puts "  [UPDATE] UserField '#{uf.name}' -> '#{desired_uf[:name]}' (id=#{uf.id})"
      uf.update!(desired_uf) unless dry_run
    else
      puts "  [OK] UserField '#{uf.name}' (id=#{uf.id}, requirement=#{uf.requirement}, staff_only=true)"
    end
  else
    puts "  [CREATE] UserField '#{spec[:name]}' (requirement=for_all_users, show_on_signup=true, staff_only=true)"
    UserField.create!(desired_uf) unless dry_run
  end
end

puts "\n=== Done (#{dry_run ? 'DRY RUN — no changes saved' : 'APPLIED'}) ==="
if missing_settings.any?
  puts "WARNING: Unrecognized settings skipped (verify manually): #{missing_settings.join(', ')}"
end
if failed_settings.any?
  puts "WARNING: Settings rejected by Discourse validation (verify manually): #{failed_settings.join('; ')}"
end
