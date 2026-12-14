cask "ysnip" do
  arch arm: "arm64", intel: "x86_64"

  version "1.3.1"
  sha256 arm:   "4c0fb576bb96f79e68f6fd989e92a47652d2fd58df2d026c8b87d66be4b24ef4",
         intel: "274ce8d7335edfba45349c1941800451493f71dbe7ebe81d85a221729cf55724"

  url "https://github.com/izz520/YSnip/releases/download/v#{version}/YSnip-v#{version}-macOS-#{arch}.zip"
  name "YSnip"
  desc "Screenshot, annotation, pinning, recording, OCR and translation tool"
  homepage "https://github.com/izz520/YSnip"

  depends_on macos: :sonoma

  app "YSnip.app"

  zap trash: [
    "~/Library/Application Support/MSnip",
    "~/Library/Caches/com.yasol.ysnip",
    "~/Library/Caches/top.xy.msnip/History",
    "~/Library/LaunchAgents/com.yasol.ysnip.launch.plist",
    "~/Library/Preferences/com.yasol.ysnip.plist",
  ]
end
