#!/usr/bin/env bash
# install-theme.sh — Package, import, and activate the Biddestone Woods Discourse theme
# Idempotent: safe to re-run after editing portal/theme/ files.
# Usage: bash portal/scripts/install-theme.sh [path/to/theme/dir]

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_DIR="${1:-$SCRIPT_DIR/../theme}"
CONTAINER_NAME="${DISCOURSE_CONTAINER:-app}"

if [[ ! -f "$THEME_DIR/about.json" ]]; then
  echo "ERROR: Theme directory missing about.json: $THEME_DIR" >&2
  exit 1
fi

for required_asset in "assets/biddestone-logo.svg" "assets/biddestone-icon.svg"; do
  if [[ ! -f "$THEME_DIR/$required_asset" ]]; then
    echo "ERROR: Missing required asset: $THEME_DIR/$required_asset" >&2
    exit 1
  fi
done

if ! docker inspect -f '{{.State.Running}}' "$CONTAINER_NAME" 2>/dev/null | grep -qx "true"; then
  echo "ERROR: Discourse container '$CONTAINER_NAME' is not running." >&2
  exit 1
fi

TMP_HOST_DIR="$(mktemp -d /tmp/biddestone-theme-pkg.XXXXXX)"
TMP_CONTAINER_DIR="/tmp/biddestone-theme-install"

cleanup() {
  rm -rf "$TMP_HOST_DIR"
  docker exec "$CONTAINER_NAME" rm -rf "$TMP_CONTAINER_DIR" >/dev/null 2>&1 || true
}
trap cleanup EXIT

ZIP_PATH="$TMP_HOST_DIR/biddestone-theme.zip"

echo "[1/4] Packaging theme from $THEME_DIR ..."
python3 - "$THEME_DIR" "$ZIP_PATH" <<'PY'
import os
import sys
import zipfile

theme_dir = os.path.abspath(sys.argv[1])
zip_path = sys.argv[2]
skip_names = {".DS_Store", "Thumbs.db", ".git"}

count = 0
with zipfile.ZipFile(zip_path, "w", compression=zipfile.ZIP_DEFLATED) as zf:
    for root, dirs, files in os.walk(theme_dir):
        dirs[:] = sorted(d for d in dirs if d not in skip_names)
        for fname in sorted(files):
            if fname in skip_names:
                continue
            full_path = os.path.join(root, fname)
            rel_path = os.path.relpath(full_path, theme_dir).replace(os.sep, "/")
            zf.write(full_path, rel_path)
            count += 1

print(f"Packaged {count} files into {zip_path}")
PY

echo "[2/4] Copying theme archive and SVG brand assets into container '$CONTAINER_NAME' ..."
docker exec "$CONTAINER_NAME" rm -rf "$TMP_CONTAINER_DIR"
docker exec "$CONTAINER_NAME" mkdir -p "$TMP_CONTAINER_DIR"
docker cp "$ZIP_PATH" "$CONTAINER_NAME:$TMP_CONTAINER_DIR/biddestone-theme.zip"
docker cp "$THEME_DIR/assets/biddestone-logo.svg" "$CONTAINER_NAME:$TMP_CONTAINER_DIR/biddestone-logo.svg"
docker cp "$THEME_DIR/assets/biddestone-icon.svg" "$CONTAINER_NAME:$TMP_CONTAINER_DIR/biddestone-icon.svg"

echo "[3/4] Importing theme, assigning Birch/Pine color schemes, and uploading logos ..."
docker exec -i "$CONTAINER_NAME" rails runner - <<'RUBY'
THEME_NAME = "Biddestone Woods"
LIGHT_SCHEME_NAME = "Biddestone Birch"
DARK_SCHEME_NAME = "Biddestone Pine"
BASE_DIR = "/tmp/biddestone-theme-install"

actor = User.where(admin: true).where("id > 0").order(:id).first || Discourse.system_user
existing = Theme.find_by(name: THEME_NAME)

puts "Actor: #{actor.username} (id=#{actor.id})"
puts existing ? "Updating existing theme id=#{existing.id} (#{existing.name})" : "Importing new theme '#{THEME_NAME}'"

theme = RemoteTheme.update_zipped_theme(
  File.join(BASE_DIR, "biddestone-theme.zip"),
  "biddestone-theme.zip",
  user: actor,
  theme_id: existing&.id,
  run_migrations: true,
)

light_scheme = ColorScheme.find_by(theme_id: theme.id, name: LIGHT_SCHEME_NAME)
dark_scheme = ColorScheme.find_by(theme_id: theme.id, name: DARK_SCHEME_NAME)

[light_scheme, dark_scheme].compact.each do |scheme|
  scheme.update!(user_selectable: true) unless scheme.user_selectable
end

theme.user_selectable = true
theme.enabled = true if theme.respond_to?(:enabled=)
theme.color_scheme_id = light_scheme.id if light_scheme
if dark_scheme && theme.respond_to?(:dark_color_scheme_id=)
  theme.dark_color_scheme_id = dark_scheme.id
end
theme.save!

# Trigger stylesheet compilation to catch any SCSS syntax or token errors before activating as default
theme.theme_fields.reload
if defined?(Stylesheet::Manager)
  begin
    Stylesheet::Manager.new(theme_id: theme.id).stylesheet_data(:desktop_theme)
    Stylesheet::Manager.new(theme_id: theme.id).stylesheet_data(:mobile_theme)
  rescue => e
    warn "Stylesheet compile warning/error: #{e.class}: #{e.message}"
    raise
  end
end

errors = theme.theme_fields.reload.where.not(error: [nil, ""])
if errors.any?
  errors.each do |field|
    warn "THEME FIELD ERROR [target=#{field.target_id} name=#{field.name}]: #{field.error}"
  end
  abort "Theme compilation failed with #{errors.count} error(s)."
end

theme.set_default!

if dark_scheme && SiteSetting.respond_to?(:default_dark_mode_color_scheme_id=)
  SiteSetting.default_dark_mode_color_scheme_id = dark_scheme.id
end

def upload_brand_asset(path, filename, actor)
  File.open(path, "rb") do |file|
    upload = UploadCreator.new(
      file,
      filename,
      type: "site_setting",
      for_site_setting: true,
    ).create_for(actor.id)

    unless upload&.persisted?
      msg = upload ? upload.errors.full_messages.join(", ") : "nil upload"
      abort "Failed to upload #{filename}: #{msg}"
    end
    upload
  end
end

logo_upload = upload_brand_asset(
  File.join(BASE_DIR, "biddestone-logo.svg"),
  "biddestone-logo.svg",
  actor,
)
icon_upload = upload_brand_asset(
  File.join(BASE_DIR, "biddestone-icon.svg"),
  "biddestone-icon.svg",
  actor,
)

%i[logo logo_dark mobile_logo mobile_logo_dark].each do |setting|
  SiteSetting.public_send("#{setting}=", logo_upload) if SiteSetting.respond_to?("#{setting}=")
end

%i[logo_small logo_small_dark favicon].each do |setting|
  SiteSetting.public_send("#{setting}=", icon_upload) if SiteSetting.respond_to?("#{setting}=")
end

# Align outbound email accents with public website palette (Hemlock / Ivory / Moss)
email_colors = {
  email_accent_bg_color: "1f3b2d",
  email_accent_fg_color: "eef1e8",
  email_link_color: "2e5e3f",
}
email_colors.each do |setting, hex|
  next unless SiteSetting.respond_to?("#{setting}=")
  default_val = SiteSetting.defaults[setting].to_s
  formatted = default_val.start_with?("#") ? "##{hex}" : hex
  SiteSetting.public_send("#{setting}=", formatted)
end

Theme.clear_cache! if Theme.respond_to?(:clear_cache!)
Stylesheet::Manager.clear_theme_cache! if defined?(Stylesheet::Manager) && Stylesheet::Manager.respond_to?(:clear_theme_cache!)

puts "=== Biddestone Woods Theme Installed ==="
puts "Theme ID:           #{theme.id} (#{theme.name})"
puts "Default Theme ID:   #{SiteSetting.default_theme_id}"
puts "Light Color Scheme: #{light_scheme&.name} (id=#{light_scheme&.id})"
puts "Dark Color Scheme:  #{dark_scheme&.name} (id=#{dark_scheme&.id})"
puts "Logo Upload:        #{logo_upload.url}"
puts "Icon/Favicon:       #{icon_upload.url}"
puts "Compilation Errors: 0"
RUBY

echo "[4/4] Done! Refresh https://community.biddestonewoods.us to verify."
