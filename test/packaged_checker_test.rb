# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"
require "rbconfig"

class PackagedCheckerTest < Minitest::Test
  def test_retired_gate_settings_do_not_start_a_process_or_withdraw_types
    Dir.mktmpdir do |root|
      %w[lib config sig].each { Dir.mkdir(File.join(root, _1)) }
      File.write(File.join(root, "shop.gemspec"), "Gem::Specification.new { |s| s.name = 'shop' }")
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      File.write(File.join(root, "Steepfile"), "target :lib do\n  signature 'sig'\n  check 'lib'\nend\n")
      File.write(File.join(root, "lib/cart.rb"), <<~SOURCE)
        class Cart
          def price; 7; end
          def initialize; @count = 1; end
        end
      SOURCE
      checker = File.join(root, "checker")
      File.write(checker, "#!/bin/sh\ntouch '#{root}/called'\nexit 1\n")
      File.chmod(0o700, checker)
      env = {
        "SIGFACTORY_CORE_CHECKER" => checker,
        "SIGFACTORY_CORE_IVAR" => "1",
        "SIGFACTORY_CORE_RESULTS" => "1",
        "SIGFACTORY_CORE_HYPOTHESES" => "H_checker_site",
        "SIGFACTORY_LEDGER" => "1"
      }
      lib = File.expand_path("../lib", __dir__)
      output, status = Open3.capture2e(env, RbConfig.ruby, "-I", lib, "-rbundler/setup", "-rsigfactory",
        "-e", 'exit Sigfactory::CLI.new.run(["rbs"])', chdir: root)
      assert status.success?, output
      refute File.exist?(File.join(root, "called"))
      signature = File.read(File.join(root, "sig/sigfactory/cart.rbs"))
      assert_includes signature, "@count: ::Integer"
      assert_match(/def price: .* -> ::Integer/, signature)
    end
  end
end
