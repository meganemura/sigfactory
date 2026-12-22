# frozen_string_literal: true

require "test_helper"
require "open3"
require "digest"
require "json"
require "rbs"

# Run this file from the checkout under test, using that checkout's test_helper.
class LiteralAdoption < Minitest::Test
  def constant(path, owner, name)
    declarations = RBS::Parser.parse_signature(File.read(path)).last
    classes = declarations.select { |decl| decl.name.to_s.delete_prefix("::") == owner }
    assert_equal 1, classes.size, owner
    members = classes.first.members.grep(RBS::AST::Declarations::Constant)
    found = members.select { |decl| decl.name.to_s == name }
    assert_equal 1, found.size, name
    found.first.type.to_s
  end

  def test_scalar_and_refined_call
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.unlink(File.join(root, Sigfactory::Workspace::FACTS))
      Probe.write(root, "app/models/literal_control.rb", <<~RUBY_SRC)
        class LiteralControl
          MAX_EDIT_MINS = 90
        end
      RUBY_SRC
      Probe.write(root, "app/models/ref_probe.rb", <<~RUBY_SRC)
        module RefProbe
          refine Array do
            def freeze = 7
          end
        end
      RUBY_SRC
      Probe.write(root, "app/models/ref_use.rb", <<~RUBY_SRC)
        module RefUse
          using RefProbe
          LIST = ["x"].freeze
        end
      RUBY_SRC
      script = <<~CODE
        require_relative "config/environment"
        Rails.application.eager_load!
        p [LiteralControl::MAX_EDIT_MINS, RefUse::LIST]
      CODE
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      assert_equal "[90, 7]", out.lines.last.strip
      status, stdout, stderr = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, stdout + stderr
      dir = File.join(root, "sig/sigfactory")
      if (manifest = ENV["LITERAL_MANIFEST"])
        paths = Dir.glob("**/*.rbs", base: dir).sort
        hashes = paths.to_h { |path| [path, Digest::SHA256.file(File.join(dir, path)).hexdigest] }
        File.open(manifest, "wx") { |file| file.puts JSON.pretty_generate(hashes) }
      end
      scalar = constant(File.join(dir, "literal_control.rbs"), "LiteralControl", "MAX_EDIT_MINS")
      call = constant(File.join(dir, "ref_use.rbs"), "RefUse", "LIST")
      p scalar: scalar, refined_call: call
      assert_equal "untyped", call
      expected = { "baseline" => "untyped", "candidate" => "::Integer" }.fetch(ENV.fetch("LITERAL_MODE", "baseline"))
      assert_equal expected, scalar
    end
  end
end
