class Bluepill < Formula
  desc "Headless zero-Electron macOS iMessage, SMS & RCS relay daemon + Cloud Relay + Web UI for BluePill"
  homepage "https://bluepill.app"
  url "https://github.com/nertwork/bluepill/archive/refs/tags/v1.3.0.tar.gz"
  sha256 "89f4170036e1ea0c47cd9b9af4741281a861d408a1ebc7c4a9c971b13041a933"
  version "1.3.0"
  license "MIT"
  head "https://github.com/nertwork/bluepill.git", branch: "main"

  bottle do
    root_url "https://github.com/nertwork/bluepill/releases/download/v1.3.0"
    sha256 cellar: :any_skip_relocation, all: "50ddb775973859ca512c114bbe190c3c400316ead9a9fc001184c79c5491d966"
  end

  def install
    bin.install "server/bluepill_server.py" => "bluepill-server"
    bin.install_symlink "bluepill-server" => "imsgd"
    if OS.mac? && File.exist?("server/macos/BluePillPhotoHelper.m")
      helper_app = libexec/"BluePillPhotoHelper.app"
      (helper_app/"Contents/MacOS").mkpath
      cp "server/macos/BluePillPhotoHelper-Info.plist", helper_app/"Contents/Info.plist"
      system "/usr/bin/clang",
             "-arch", "x86_64", "-arch", "arm64",
             "-mmacosx-version-min=13.0",
             "-fobjc-arc",
             "-Wall", "-Wextra", "-Werror",
             "-framework", "Foundation",
             "-framework", "Photos",
             "-framework", "ApplicationServices",
             "-framework", "CoreServices",
             "-Wl,-sectcreate,__TEXT,__info_plist,server/macos/BluePillPhotoHelper-Info.plist",
             "-o", helper_app/"Contents/MacOS/BluePillPhotoHelper",
             "server/macos/BluePillPhotoHelper.m"
      system "codesign", "-f", "-s", "-", "-i", "com.nertwork.bluepill.photo-helper", helper_app
    end
  end

  def post_install
    help_out = Utils.safe_popen_read(bin/"bluepill-server", "--help")
    if help_out.include?("preflight")
      system bin/"bluepill-server", "preflight", "--no-fix"
    else
      system bin/"bluepill-server", "--selftest"
    end
  rescue StandardError
    nil
  end

  def caveats
    <<~EOS
      BluePill Cloud Setup (Default — Zero Port-Forwarding):
        1. bluepill-server login
           (Opens https://bluepill.app/portal to link your Mac to BluePill Cloud)
        2. bluepill-server setup-permissions
           (Installs BluePillPhotoHelper.app from #{opt_libexec}/BluePillPhotoHelper.app into
            /Library/Application Support/BluePill/ or ~/Library/Application Support/BluePill/
            outside Homebrew's sandbox, and checks Full Disk Access, Photos access, and
            unified Notes/Calendar Automation)
        3. brew services start bluepill
        4. Grant any remaining macOS Permissions (System Settings -> Privacy & Security):
           - Full Disk Access: allow Terminal / Homebrew Python (reads chat.db, Notes, Calendar, Photos)
           - Photos: allow BluePillPhotoHelper.app Full Access (required for iCloud Photos deletion)
           - Automation: allow BluePillPhotoHelper.app to control Notes.app and Calendar.app (and Python / bluepill-server for Messages.app)
        5. Verify everything is green:
           bluepill-server doctor

      Cloud Managed Updates (BluePill Cloud Perk):
        When linked to BluePill Cloud, background stable update checks run
        automatically and require explicit confirmation in the UI or via:
          bluepill-server update-status
          bluepill-server update --confirm

      Local-Only / iCloud Hub Preflight:
        Verify Full Disk Access & macOS permissions:
          bluepill-server setup-permissions --check-only
          bluepill-server preflight
        Check Cloud Relay status at any time:
          bluepill-server relay-status

      All three iCloud Hub modules (Notes, Calendar, Photos) are enabled by default
      and configured in ~/.config/bluepill/server.json (relay config in ~/.config/bluepill/relay.json).
      Run local-only without Cloud Relay using: bluepill-server serve --no-relay
    EOS
  end

  service do
    run [opt_bin/"bluepill-server", "serve", "--port", "1235"]
    keep_alive true
    working_dir var
    log_path var/"log/bluepill-server.log"
    error_log_path var/"log/bluepill-server.err.log"
  end

  test do
    assert_match "bluepill-server 1.3.0", shell_output("#{bin}/bluepill-server --version")
    help_out = shell_output("#{bin}/bluepill-server --help")
    if help_out.include?("preflight")
      assert_match "\"status\":", shell_output("#{bin}/bluepill-server preflight --no-fix")
    else
      system bin/"bluepill-server", "--selftest"
    end
  end
end
