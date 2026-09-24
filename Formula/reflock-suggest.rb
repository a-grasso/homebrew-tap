require "language/python"

class ReflockSuggest < Formula
  include Language::Python::Shebang

  desc "Lockfile for cross-references, with `reflock suggest` and its model runtime"
  homepage "https://github.com/a-grasso/reflock"
  url "https://github.com/a-grasso/reflock/archive/refs/tags/v0.5.0.tar.gz"
  sha256 "db9619c37858c7ba4d74d0886b3a3253cf1d34eaf5be2b3d26165c0e21d6f868"
  license "MIT"

  depends_on arch: :arm64
  depends_on macos: :sonoma
  depends_on "python@3.13"

  resource "onnxruntime" do
    url "https://files.pythonhosted.org/packages/f0/75/508454c5d01f31641dabc597fe559594c931a520a2673031179319d0afd8/onnxruntime-1.30.0-cp313-cp313-macosx_14_0_arm64.whl"
    sha256 "05e4fc41711d1f4abd19a9124b5be7a65a506cb2670a7f14b16162ef13c58134"
  end

  resource "numpy" do
    url "https://files.pythonhosted.org/packages/2f/06/9dc9e48b5e5e941c8b10350c5ff2d721da42a20517d911d15544246775ff/numpy-2.5.3-cp313-cp313-macosx_11_0_arm64.whl"
    sha256 "92f30e89b8ee0ecf363033576c422b2f58fed6a80bed0aa48dff6d14c654663e"
  end

  def install
    # reflock.py is the entry point, but the implementation lives in
    # the reflock_lib package beside it - installing the script alone
    # ships a command that dies on import. Both go to libexec; the
    # symlink into bin is safe because Python resolves it before
    # putting the script's directory on sys.path, which is the same
    # property install.sh relies on.
    libexec.install "reflock.py", "reflock_lib"
    # ONNX Runtime has no source distribution, so these are wheels, and
    # --no-deps because reflock needs only its inference session: the
    # rest of its declared dependencies serve the converter tooling.
    python = Formula["python@3.13"].opt_bin/"python3.13"
    venv = libexec/"venv"
    system python, "-m", "venv", "--without-pip", venv
    wheels = resources.map do |r|
      whl = buildpath/File.basename(r.url)
      cp r.cached_download, whl
      whl
    end
    system python, "-m", "pip", "--python", venv/"bin/python", "install",
           "--no-deps", "--no-index", "--no-compile", *wheels
    rewrite_shebang python_shebang_rewrite_info(venv/"bin/python"), libexec/"reflock.py"
    bin.install_symlink libexec/"reflock.py" => "reflock"
  end

  test do
    # Exercising a real stamp/check round trip, not just --help: a
    # formula that ships an unimportable or unrunnable command must
    # fail here rather than in a user's terminal.
    assert_match "reflock #{version}", shell_output("#{bin}/reflock --version")
    (testpath/"t.md").write("# H\n\n## Decision\n\nWe chose X.\n")
    (testpath/"a.md").write("Per [d](t.md#decision)<!--@-->.\n")
    system bin/"reflock", "stamp"
    assert_match(/<!--@[0-9a-f]{8}-->/, (testpath/"a.md").read)
    system bin/"reflock", "check"
    system libexec/"venv/bin/python", "-c", "import numpy, onnxruntime"
    # Nothing to pin: exits 0 before the model is needed, so no download.
    system "git", "init", "-q"
    system bin/"reflock", "suggest", "--dry-run"
  end
end
