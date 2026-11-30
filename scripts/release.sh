#!/bin/sh
# Release rex-activity: build for macOS and Linux, publish a GitHub release, and
# update the Homebrew formula in travelingflwr/homebrew-tap.
#
# Usage: scripts/release.sh v0.1.0 [notes-file]
set -eu

version=${1:?usage: scripts/release.sh vX.Y.Z [notes-file]}
notes=${2:-}
case $version in v[0-9]*) ;; *) echo "version must look like v0.1.0" >&2; exit 2 ;; esac
plain=${version#v}
repo=travelingflwr/rex-activity
tap=travelingflwr/homebrew-tap
root=$(cd "$(dirname "$0")/.." && pwd)
dist="$root/dist/$version"

cd "$root"
if [ -n "$(git status --porcelain)" ]; then
  echo "commit your changes first" >&2
  exit 1
fi
go vet ./...
go test ./...

rm -rf "$dist"
mkdir -p "$dist"
for target in darwin/arm64 darwin/amd64 linux/arm64 linux/amd64; do
  os=${target%/*}
  arch=${target#*/}
  name="rex-activity_${plain}_${os}_${arch}"
  stage="$dist/$name"
  mkdir -p "$stage"
  GOOS=$os GOARCH=$arch CGO_ENABLED=0 go build -trimpath \
    -ldflags "-s -w -X main.version=$version" -o "$stage/rex-activity" .
  cp LICENSE README.md "$stage/"
  tar -C "$dist" -czf "$dist/$name.tar.gz" "$name"
  rm -rf "$stage"
  echo "built $name.tar.gz"
done
(cd "$dist" && shasum -a 256 ./*.tar.gz | sed 's| \./| |' > checksums.txt)

git tag -a "$version" -m "rex-activity $version"
git push origin "$version"
if [ -n "$notes" ]; then
  gh release create "$version" "$dist"/*.tar.gz "$dist/checksums.txt" --repo "$repo" --title "rex-activity $version" --notes-file "$notes"
else
  gh release create "$version" "$dist"/*.tar.gz "$dist/checksums.txt" --repo "$repo" --title "rex-activity $version" --generate-notes
fi

# The Homebrew formula.
sum() { grep "rex-activity_${plain}_$1.tar.gz" "$dist/checksums.txt" | cut -d' ' -f1; }
url="https://github.com/$repo/releases/download/$version"
formula=$(cat <<EOF
class RexActivity < Formula
  desc "Every coding agent running in Rex, at a glance, in a terminal pane"
  homepage "https://github.com/$repo"
  version "$plain"
  license "MIT"

  on_macos do
    on_arm do
      url "$url/rex-activity_${plain}_darwin_arm64.tar.gz"
      sha256 "$(sum darwin_arm64)"
    end
    on_intel do
      url "$url/rex-activity_${plain}_darwin_amd64.tar.gz"
      sha256 "$(sum darwin_amd64)"
    end
  end

  on_linux do
    on_arm do
      url "$url/rex-activity_${plain}_linux_arm64.tar.gz"
      sha256 "$(sum linux_arm64)"
    end
    on_intel do
      url "$url/rex-activity_${plain}_linux_amd64.tar.gz"
      sha256 "$(sum linux_amd64)"
    end
  end

  def install
    bin.install "rex-activity"
  end

  def caveats
    <<~EOS
      Add Activity to the Rex command palette:
        rex-activity rex-install
      For plan usage, put `rex-activity statusline` in front of your
      Claude Code status line command (see the README).
      ★ Like it? A star helps others find it: https://github.com/$repo
    EOS
  end

  test do
    assert_match "rex-activity $version", shell_output("#{bin}/rex-activity --version")
  end
end
EOF
)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
gh repo clone "$tap" "$work/tap" -- --quiet
mkdir -p "$work/tap/Formula"
printf '%s\n' "$formula" > "$work/tap/Formula/rex-activity.rb"
cd "$work/tap"
git add Formula/rex-activity.rb
git commit -qm "rex-activity $version"
git push -q
echo "released $version: https://github.com/$repo/releases/tag/$version"
