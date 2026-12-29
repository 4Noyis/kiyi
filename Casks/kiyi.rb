cask "kiyi" do
  version "1.5.4"
  sha256 "0f88261381caa0f06f7cb69c625988bf6a9563a45ee36b8d46c9ed2122eee6cd"

  url "https://github.com/4Noyis/kiyi/releases/download/v#{version}/Kiyi-#{version}-arm64.zip"
  name "Kıyı"
  desc "Menu bar app for running a local Discord proxy"
  homepage "https://kiyi.dev/"

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Kiyi.app"
end
