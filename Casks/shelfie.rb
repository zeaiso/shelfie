cask "shelfie" do
  version "0.3.1"
  sha256 "dfd704a690a499df587a08db6a1140d83bb4b37820e72cf80d1a5bfe5e760cf0"

  url "https://github.com/zeaiso/shelfie/releases/download/v#{version}/Shelfie-#{version}.zip"
  name "Shelfie"
  desc "Make, see and keep your terminal shortcuts in one place"
  homepage "https://zeaiso.github.io/shelfie/"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma

  app "Shelfie.app"

  zap trash: [
    "~/.config/fish/conf.d/shelfie.fish",
    "~/.shelfie.sh",
    "~/Library/Application Support/Shelfie",
    "~/Library/Preferences/io.github.zeaiso.shelfie.plist",
  ]
end
