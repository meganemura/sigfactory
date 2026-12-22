# Run with bundle exec ruby -Itest PATH. MODEL=1 adds a hypothetical RBS,
# not a claim that the generator emits it.
require "test_helper"

class InterfaceGuards < Minitest::Test
  def test_skipped_reads
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      path = "app/models/guarded_reads.rb"
      Probe.write(root, path, <<~'SRC')
        class GuardedReads
          def safe(x, target) = target&.push(x.title)
          def memo(x, old) = old ||= x.title
          def both(x, old) = old &&= x.title
          def eager(x) = x.title
          def try_safe = safe(7, nil)
          def try_memo = memo(7, true)
          def try_both = both(7, false)
          def try_eager = eager(7)
        end
      SRC
      script = <<~'SRC'
        require "./config/environment"
        reader = GuardedReads.new
        abort unless [reader.try_safe, reader.try_memo, reader.try_both] == [nil, true, false]
        begin
          reader.try_eager
          abort
        rescue NoMethodError => e
          raise unless e.name == :title && e.receiver == 7
        end
      SRC
      _, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      if ENV["MODEL"]
        signature = <<~'RBS'
          interface _Needs_title
            def title: (?) -> untyped
          end
          class GuardedReads
            def safe: (_Needs_title, untyped) -> untyped
            def memo: (_Needs_title, untyped) -> untyped
            def both: (_Needs_title, untyped) -> untyped
            def eager: (_Needs_title) -> untyped
          end
        RBS
        signature = signature.lines.reject { _1.match?(/def (safe|memo|both):/) }.join if ENV["MODEL"] == "eager"
        Probe.write(root, "sig/guarded_reads.rbs", signature)
      end
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      puts msg
      assert_includes [0, 1], code, err
      lines = msg.scan(/guarded_reads\.rb:(\d+):/).flatten.map(&:to_i).uniq.sort
      expected = {nil => [], "1" => [6, 7, 8, 9], "eager" => [9]}
      assert_equal expected.fetch(ENV["MODEL"]), lines
    end
  end
end
