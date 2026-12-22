# frozen_string_literal: true

# Run from the target checkout: bundle exec ruby -Itest PATH -n /child_override/
require_relative "load_edit"

class LoadEditTest
  %w[42 super].each do |body|
    define_method("test_child_override_#{body}") do
      Dir.mktmpdir do |root|
        Shop.copy(root, database: true)
        Probe.write(root, "app/models/gift_coupon.rb", <<~SRC)
          class GiftCoupon < Coupon
            def self.count = #{body}
          end
        SRC
        Probe.write(root, "app/models/installer.rb", <<~SRC)
          class Installer
            module LocalCount
              def count = "local"
            end
            def self.run = Coupon.extend(LocalCount)
          end
        SRC
        script = <<~SRC
          require "./config/environment"
          Rails.application.eager_load!
          # Exercise the existing dispatch observer with a sample, not a proof.
          require #{File.expand_path("../experiments/method_ast/dispatch_cache", __dir__).inspect}
          cache = DispatchCache.new(GiftCoupon, :count)
          first = cache.check { |method| method.call.is_a?(Integer) }
          before = GiftCoupon.method(:count)
          abort unless before.owner == GiftCoupon.singleton_class && before.call.is_a?(Integer)
          # Snapshot before mutation. Asking an old Method for super_method
          # later can already see the updated chain.
          definitions = []
          slots = lambda do |head|
            following = head.super_method
            owners = GiftCoupon.singleton_class.ancestors
            stop = owners.index(following.owner)
            abort unless owners.first == head.owner && stop && stop.positive?
            abort unless owners.take(stop + 1).uniq.size == stop + 1
            owners.take(stop + 1).map do |owner|
              method = [head, following].find { |m| m.owner == owner }
              next nil unless method
              definitions << method unless definitions.include?(method)
              definitions.index(method)
            end
          end
          old = slots.call(before)
          original = before.super_method.owner
          Installer.run
          after = GiftCoupon.method(:count)
          abort unless after.owner == before.owner
          abort unless original != Installer::LocalCount && after.super_method.owner == Installer::LocalCount
          abort unless Coupon.count == "local" && Comment.count.is_a?(Integer)
          second = cache.check { |method| method.call.is_a?(Integer) }
          puts JSON.generate([first, second, original.name, after.super_method.owner.name, old, slots.call(after), after.call])
        SRC
        out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-rjson", "-e", script, chdir: root) }
        assert ok.success?, err
        observed = JSON.parse(out.lines.last)
        p [body, observed.first(4), observed[4].length, observed[5].length, observed.last]
        assert_equal(body == "super" ? "local" : 42, observed.last)
        assert_equal ["checked", "reused"], observed.first(2) if body == "42"
        refute_equal "reused", observed[1] if body == "super"
        check_path(body, observed[4], observed[5], observed[1])
        FileUtils.rm_f(File.join(root, Sigfactory::Workspace::FACTS))
        code, msg, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, code, msg + err
        rows = snapshot(root)
        p [body, rows]
        assert_equal [["untyped"], "checked", ["not_eligible"], false], rows.fetch("Coupon")
        if body == "super"
          assert_equal [["untyped"], "checked", ["not_eligible"], false], rows.fetch("GiftCoupon")
        end
      end
    end
  end

  # One super hop only. Ruby supplies the two resolved methods, their
  # identity, and the observed ancestor order. The fixture supplies the
  # super flag. Lean checks the path and cache decision on these inputs.
  def check_path(body, old, fresh, decision)
    assert_equal [0, 1], old.compact
    assert_equal [0, 2], fresh.compact
    slots = ->(chain) { "[" + chain.map { _1.nil? ? ".miss" : ".body #{Integer(_1)}" }.join(", ") + "]" }
    Dir.mktmpdir do |dir|
      %w[Lookup Super].each { FileUtils.cp("verification/experiments/method_ast/#{_1}.lean", dir) }
      replay = File.join(dir, "Replay.lean")
      claim = if body == "42"
                "example : path continues oldChain = path continues newChain := preserved continues (by decide)"
              else
                "example : reuse continues oldChain newChain = false := invalidate continues (by decide)"
              end
      File.write(replay, <<~LEAN)
        import Super
        open Lookup SuperLookup
        def oldChain : List Slot := #{slots.call(old)}
        def newChain : List Slot := #{slots.call(fresh)}
        def continues (n : Nat) := #{body == "super" ? "n == 0" : "false"}
        example : resolve oldChain = resolve newChain := by decide
        example : target oldChain 0 ≠ target newChain 0 := by decide
        example : reuse continues oldChain newChain = #{decision == "reused"} := by decide
        #{claim}
        example : update continues oldChain newChain = path continues newChain :=
          update_eq continues oldChain newChain
      LEAN
      log, ok = Open3.capture2e({ "SIGFACTORY_LEAN_CACHE" => dir }, "bin/lean-run", "--check", replay)
      assert ok.success?, log
      refute_includes log, "sorryAx"
    end
  end
end
