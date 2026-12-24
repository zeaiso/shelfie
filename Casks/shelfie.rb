cask "shelfie" do
  version "0.3.0"
  sha256 "9c6284df22c6dc722261c03b779ee4ed19acbb7dc9f27945c9d5075d97e95c72"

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
