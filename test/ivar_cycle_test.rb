# frozen_string_literal: true

require "test_helper"
require "open3"

class IvarCycleTest < Minitest::Test
  ROOT = File.join(__dir__, "fixtures/ivar_cycle")
  SOURCE = File.read(File.join(ROOT, "source.txt"))

  def signatures(source)
    old = ENV["SIGFACTORY_IVAR_CYCLE"]
    Dir.mktmpdir do |root|
      Probe.write(root, "probe.gemspec", 'Gem::Specification.new { |s| s.name = "probe" }')
      Probe.write(root, "lib/probe.rb", source)
      ENV.delete("SIGFACTORY_IVAR_CYCLE")
      assert_equal 0, Shop.sigfactory(root, "init").first
      Probe.write(root, "config/sigfactory.rb", "Sigfactory.types_from_bodies = true\n")
      %w[0 1].map do |flag|
        ENV["SIGFACTORY_IVAR_CYCLE"] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        refute_includes out, "still changed"
        File.read(File.join(root, "sig/sigfactory/box.rbs"))
      end
    end
  ensure
    ENV["SIGFACTORY_IVAR_CYCLE"] = old
  end

  def test_generated_diff_and_subclass_counterexample
    before, after = signatures(SOURCE)
    Dir.mktmpdir do |dir|
      paths = [before, after].each_with_index.map do |text, i|
        path = File.join(dir, i.to_s)
        File.write(path, text)
        path
      end
      diff, status = Open3.capture2("diff", "-u", "--label", "baseline", "--label", "candidate", *paths)
      assert_equal 1, status.exitstatus
      assert_equal File.read(File.join(ROOT, "box.diff")), diff
    end
    child = SOURCE.sub("class Other", "class Other < Box")
    scope = Module.new
    scope.module_eval(child)
    object = scope.const_get(:Other).new
    object.seed
    object.transfer
    object.copy_back
    object.replace
    assert_equal "s", object.read
    baseline, candidate = signatures(child)
    assert_equal baseline, candidate
    refute_includes candidate, "@left:"
  end

  def test_implicit_root_can_write_and_static_mixin_must_preserve_seed
    [SOURCE.sub("class Other", "class Object"),
     SOURCE.sub("class Box", "class Box\n  include Writer")].each do |source|
      baseline, candidate = signatures(source)
      assert_equal baseline, candidate
      assert_match(/def seed: .* -> ::Integer$/, candidate)
      refute_includes candidate, "@left:"
    end
  end
end
