class Hudson < Formula
  MACOS_FROM_SOURCE = "no prebuilt hudson archive exists for macOS. Build it " \
                      "from a checkout of neon-law/navigator at the release " \
                      "you deploy: `cargo install --locked --path deploy " \
                      "--bin hudson`. The Operating Neon Law Navigator " \
                      "workshop walks through it.".freeze

  desc "Neon Law Navigator operator CLI"
  # The product page; `webapp::source_repository::NAVIGATOR_HREF` is the same
  # URL the public footer links.
  homepage "https://www.neonlaw.com/navigator"
  version "26.11.30-rc.1"
  # The installed CLI offers either license; the tap has its own terms.
  license any_of: ["MIT", "Apache-2.0"]

  on_macos do
    # Navigator publishes no macOS hudson archive. Hudson is the operator CLI:
    # operators run it rarely and already work from a checkout, so on a Mac
    # they build it from that checkout.
    on_arm do
      odie MACOS_FROM_SOURCE
    end

    on_intel do
      odie MACOS_FROM_SOURCE
    end
  end

  on_linux do
    on_intel do
      url "https://github.com/neon-law/navigator/releases/download/26.11.30-rc.1/hudson-26.11.30-rc.1-linux.tar.gz"
      sha256 "d0e0ae7b50c1e1e9e9fc1d5dbb92efe0c18e26eb48385009eb755b56ecf42f05"
    end

    on_arm do
      # The release publishes an x86_64 Linux hudson archive only.
      odie "no prebuilt hudson archive exists for arm64 Linux. Install on " \
           "x86_64 Linux, or build from a checkout of neon-law/navigator."
    end
  end

  def install
    # x86_64 Linux is the one supported platform: it installs the prebuilt
    # archive its `on_linux` block names. Nothing reaches `install` on macOS
    # or arm64 Linux — the `odie` calls above abort before Homebrew gets here.
    bin.install "hudson"

    # Stage the CLI's own license grants and notices from the release archive.
    prefix.install "LICENSE", "LICENSE-MIT", "LICENSE-APACHE-2", "NOTICE"
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/hudson --version")
    %w[LICENSE LICENSE-MIT LICENSE-APACHE-2 NOTICE].each do |name|
      assert_path_exists prefix/name
      refute_empty (prefix/name).read
    end
  end
end
