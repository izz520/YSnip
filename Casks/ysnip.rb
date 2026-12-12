cask "ysnip" do
  arch arm: "arm64", intel: "x86_64"

  version "1.3.0"
  sha256 arm:   "c5e93a88fa7ee635ae9f9355272d167579f6a2c5cb06f8b57be7236f9fd6f8f4",
         intel: "112d4950da5a5427f2162cc652e7d2ded9b2c181d952d9e0d89ecd469a188d7e"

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
