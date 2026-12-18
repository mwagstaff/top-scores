#!/usr/bin/env bash
set -euo pipefail

source_dir=$(cd "$(dirname "$0")/.." && pwd -P)
copy=$(mktemp -d "${source_dir%/*}/top-scores-web-work.XXXXXXXX")
trap 'rm -rf -- "$copy"' ERR
rsync -a --exclude='*.log' --exclude='*.log.*' --exclude='.local-logs/' --exclude='.git/' --exclude='node_modules/' "$source_dir/" "$copy/"
printf '%s\n' "$copy"
