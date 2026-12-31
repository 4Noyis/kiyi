cask "kiyi" do
  version "1.8.0"
  sha256 "84a7cace790e3cfb1cc477f4ad6d5c1f2390c7237180663a24b9e09f010e9ad2"

  url "https://github.com/4Noyis/kiyi/releases/download/v#{version}/Kiyi-#{version}-arm64.zip"
  name "Kıyı"
  desc "Menu bar app for running a local Discord proxy"
  homepage "https://kiyi.dev/"

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Kiyi.app"
end
