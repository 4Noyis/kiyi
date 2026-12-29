# Offline checks. Never execute a cask to read its metadata in pull requests.
require "yaml"

root = File.expand_path("..", __dir__)
categories = YAML.safe_load(File.read(File.join(root, ".github/release.yml"))).fetch("changelog").fetch("categories")
labels = categories.flat_map do |category|
  abort "Empty release category" if category.fetch("title").strip.empty?
  category.fetch("labels")
end
abort "Ambiguous release labels" unless labels.uniq == labels
abort "Missing final catchall" unless categories.last.fetch("labels") == ["*"]
abort "Missing release groups" unless (%w[accessibility enhancement bug documentation] - labels).empty?

# A development branch may be newer than the latest public ZIP. Use the
# reviewed release notes for the version pinned in the cask.
cask = File.read(File.join(root, "Casks/kiyi.rb"))
version = cask[/^  version "(\d+\.\d+(?:\.\d+)?)"$/, 1]
digest = cask[/^  sha256 "([a-f0-9]{64})"$/, 1]
abort "Expected a stable release pin" unless version && digest
notes = File.read(File.join(root, "docs/releases", "#{version}.md"))
url = 'https://github.com/4Noyis/kiyi/releases/download/v#{version}/Kiyi-#{version}-arm64.zip'
unless notes.include?("](#{url.gsub('#{version}', version)})") && notes.lines.map(&:strip).include?(digest)
  abort "ZIP or checksum differs from the reviewed release notes"
end

# Only the app bundle is installed. No scripts, uninstall actions or hooks.
lines = cask.lines.map(&:strip).reject(&:empty?)
expected = [
  'cask "kiyi" do', "version \"#{version}\"", "sha256 \"#{digest}\"", "url \"#{url}\"",
  'name "Kıyı"', 'homepage "https://kiyi.dev/"', 'auto_updates true',
  'depends_on arch: :arm64', 'depends_on macos: :sonoma', 'app "Kiyi.app"', 'end'
]
descriptions = lines.select { |line| line.match?(/\Adesc "[A-Za-z -]+"\z/) }
abort "Unexpected cask stanza" unless descriptions.size == 1 && lines - descriptions == expected
puts "Release groups and Kıyı #{version} cask metadata passed."
