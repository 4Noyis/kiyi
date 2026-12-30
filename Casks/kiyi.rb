cask "kiyi" do
  version "1.7.0"
  sha256 "6a832a26c7a135b90e6d35f28f2fb8ea79e19c1b10a4ee76ef3c86f0aa1eb432"

  url "https://github.com/4Noyis/kiyi/releases/download/v#{version}/Kiyi-#{version}-arm64.zip"
  name "Kıyı"
  desc "Menu bar app for running a local Discord proxy"
  homepage "https://kiyi.dev/"

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "Kiyi.app"
end
