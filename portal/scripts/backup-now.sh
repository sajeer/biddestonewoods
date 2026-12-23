#!/usr/bin/env bash
# Triggers an on-demand Discourse backup (PostgreSQL + uploads) to Cloudflare R2.
set -euo pipefail

echo "=== Starting on-demand Discourse backup to Cloudflare R2 ($(date -u '+%Y-%m-%d %H:%M:%SZ')) ==="
docker exec app discourse backup

echo "=== Latest R2 backup archives ==="
docker exec app rails runner '
  store = BackupRestore::BackupStore.create
  files = store.files.sort_by(&:last_modified).reverse.first(5)
  if files.empty?
    puts "No backup files returned by store."
  else
    files.each do |f|
      mb = (f.size.to_f / 1024 / 1024).round(2)
      puts "#{f.last_modified.utc.iso8601} | #{mb} MB | #{f.filename}"
    end
  end
'
