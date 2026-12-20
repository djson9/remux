#!/usr/bin/env bash
set -euo pipefail

# Pin h3nock/remux-ghostty (ghosttykit-20261129) and the small patch together.
# A clean checkout or a CI job can reuse the same verified local build.
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source_ref="6b6a5143cf6a8834f9b2c3c019f735874690b557"
zig_version="0.16.0"
patch="$repo_root/scripts/ghosttykit/pane-startup.patch"
builder="$repo_root/scripts/build_release_ghosttykit.sh"
build_id="$(
  { printf '%s\n' "$source_ref" "$zig_version"; cat "$patch" "$builder"; } |
    shasum -a 256 | awk '{print $1}'
)"
release_tag="remux-${build_id:0:12}"

# Must match the framework path in project.yml.
framework_parent="$repo_root/../ghostty-remux-upstream-rebuild/macos"
framework_path="$framework_parent/GhosttyKit.xcframework"
# Written by this script and build_release_ghosttykit.sh so an installed
# framework can be matched against the pinned release above.
provenance_path="$framework_parent/.ghosttykit-provenance"

usage() {
  echo "Usage: scripts/fetch_ghosttykit.sh [--force | --verify | --source]" >&2
  exit 2
}

mode="install"
case "${1:-}" in
  "") ;;
  --force) mode="force" ;;
  --verify) mode="verify" ;;
  --source) mode="source" ;;
  *) usage ;;
esac
[[ $# -le 1 ]] || usage

cache_root="${XDG_CACHE_HOME:-$HOME/Library/Caches}"
if [[ -d /Volumes/T4 ]]; then
  cache_root=/Volumes/T4/Caches
  export TMPDIR=/Volumes/T4/tmp
  export PATH="/Volumes/T4/Toolchains/zig-aarch64-macos-$zig_version:$PATH"
fi
export ZIG_GLOBAL_CACHE_DIR="${ZIG_GLOBAL_CACHE_DIR:-$cache_root/zig}"

prepare_source() {
  local source_dir="$1"
  git init -q "$source_dir"
  git -C "$source_dir" fetch --depth=1 --no-tags https://github.com/h3nock/remux-ghostty.git "$source_ref"
  git -C "$source_dir" checkout -q --detach "$source_ref"
  git -C "$source_dir" apply "$patch"
  # The mini keeps Xcode's optional Metal toolchain on T4. Give xcrun
  # absolute tool paths in this disposable checkout, preserving SDK selection.
  local metal_bin=/Volumes/T4/Toolchains/Metal/Metal.xctoolchain/usr/bin
  if [[ -x "$metal_bin/metal" && -x "$metal_bin/metallib" ]]; then
    sed -i '' -E "s|sdk, \"(metal(lib)?)\"|sdk, \"$metal_bin/\\1\"|" \
      "$source_dir/src/build/MetallibStep.zig"
  fi
}

# Maintainers can inspect and test the exact sources without installing a build.
if [[ "$mode" == "source" ]]; then
  source_dir="$(mktemp -d "${TMPDIR%/}/remux-ghostty.XXXXXX")"
  echo "Preparing Ghostty in $source_dir" >&2
  prepare_source "$source_dir" >&2
  printf '%s\n' "$source_dir"
  exit 0
fi

# Hashes every file in the framework. It is recorded at install so a build
# written over this path later no longer passes as the release: Ghostty's own
# build writes here without touching the provenance record.
framework_digest() {
  (cd "${1:-$framework_path}" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 shasum -a 256) |
    shasum -a 256 | awk '{print $1}'
}

installed_kind=""
installed_ref=""
installed_sha=""
installed_digest=""
if [[ -f "$provenance_path" ]]; then
  read -r installed_kind installed_ref installed_sha installed_digest <"$provenance_path" || true
fi

installed_state() {
  if [[ ! -d "$framework_path" ]]; then
    echo missing
  elif [[ "$installed_kind" == "local-build" ]]; then
    echo local-build
  elif [[ "$installed_kind" != "release" ]]; then
    echo unrecorded
  elif [[ "$installed_ref" != "$release_tag" || "$installed_sha" != "$build_id" ]]; then
    echo other-release
  elif [[ -z "$installed_digest" ]]; then
    echo undigested
  elif [[ "$installed_digest" != "$(framework_digest)" ]]; then
    echo modified
  else
    echo pinned
  fi
}

describe_state() {
  case "$1" in
    missing) echo "No GhosttyKit is installed." ;;
    local-build) echo "It was built locally from $installed_ref." ;;
    unrecorded) echo "It has no provenance record." ;;
    other-release) echo "It is release $installed_ref." ;;
    undigested) echo "It was installed before file digests were recorded, so its contents can't be checked." ;;
    modified) echo "Its files have changed since release $release_tag was installed." ;;
  esac
}

state="$(installed_state)"

if [[ "$mode" == "verify" ]]; then
  if [[ "$state" != "pinned" ]]; then
    echo "GhosttyKit at $framework_path is not the pinned release $release_tag." >&2
    describe_state "$state" >&2
    echo "Run scripts/fetch_ghosttykit.sh --force to install it." >&2
    exit 1
  fi
  echo "Verified GhosttyKit release $release_tag at $framework_path"
  exit 0
fi

if [[ "$mode" == "install" ]]; then
  case "$state" in
    pinned)
      echo "GhosttyKit release $release_tag already installed at:"
      echo "  $framework_path"
      exit 0
      ;;
    missing) ;;
    other-release)
      echo "Installed GhosttyKit ($installed_ref) does not match pinned release $release_tag; reinstalling."
      ;;
    *)
      echo "Keeping existing GhosttyKit at:"
      echo "  $framework_path"
      echo "$(describe_state "$state") The pinned release is $release_tag."
      echo "Re-run with --force to replace it with release $release_tag."
      exit 0
      ;;
  esac
fi

cache="$cache_root/remux-ghosttykit/$build_id"
cached_framework="$cache/GhosttyKit.xcframework"

# Build away from the installed copy. Publish only a complete, verified
# framework and leave the previous installation intact on build failure.
build_cache() (
  if [[ "$(zig version 2>/dev/null || true)" != "$zig_version" ]]; then
    echo "Building GhosttyKit requires Zig $zig_version and Xcode with Metal." >&2
    exit 1
  fi
  mkdir -p "$(dirname "$cache")"
  workdir="$(mktemp -d "$cache.XXXXXX")"
  trap 'rm -rf "$workdir"' EXIT
  source_dir="$workdir/source"
  prepare_source "$source_dir"
  GHOSTTY_SOURCE_DIR="$source_dir" "$builder"

  mkdir "$workdir/release"
  mv "$source_dir/macos/GhosttyKit.xcframework" "$workdir/release/"
  framework_digest "$workdir/release/GhosttyKit.xcframework" >"$workdir/release/digest"
  if [[ ! -d "$cache" ]]; then
    mv "$workdir/release" "$cache"
  fi
)

if [[ ! -d "$cache" ]]; then
  build_cache
fi

echo "Installing $release_tag at $framework_path"
mkdir -p "$framework_parent"
stage="$(mktemp -d "$framework_parent/.ghosttykit.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
ditto "$cached_framework" "$stage/GhosttyKit.xcframework"
digest="$(framework_digest "$stage/GhosttyKit.xcframework")"
if [[ "$digest" != "$(cat "$cache/digest")" ]]; then
  echo "GhosttyKit cache damaged. Remove $cache and retry." >&2
  exit 1
fi

rm -f "$provenance_path"
rm -rf "$framework_path"
mv "$stage/GhosttyKit.xcframework" "$framework_path"
printf 'release %s %s %s\n' "$release_tag" "$build_id" "$digest" >"$provenance_path"
