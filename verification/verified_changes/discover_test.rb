# frozen_string_literal: true

require "minitest/autorun"
require_relative "discover"

class DiscoverTest < Minitest::Test
  def with_app(source)
    Dir.mktmpdir do |root|
      Dir.mkdir("#{root}/app")
      File.write("#{root}/app/example.rb", source)
      yield root
    end
  end

  def test_multiple_roots_and_replay
    code = <<~'CODE'
      raise "never execute the target"
      # 日本語 .gsub("a", "b")
      def slug(a)
        "#{a}-".gsub(/[^a-z]/, "_")
      end
      def maybe(a)
        "#{a}x".gsub(/z/, "")
      end
      def label(a)
        "名:#{a}".gsub(":", "=>")
      end
      def flags(a)
        "#{a}a".gsub(/a/i, "")
      end
    CODE
    with_app(code) do |one|
      with_app("def shared(a); a.gsub('x', 'y'); end") do |two|
        report = VerifiedChanges.report([one, two]).fetch(0)
        assert_equal "Substitution.verified", report[:rule][:theorem]
        first, second = report[:apps]
        assert_equal 4, first[:calls]
        assert_equal 1, first[:skipped][:match_not_guaranteed]
        assert_equal 2, first[:skipped].values.sum
        assert_equal({ local_receiver: 1 }, second[:skipped])
        assert_empty second[:candidates]
        assert_equal %i[slug label], first[:candidates].map { _1[:method] }
        first[:candidates].each do |site|
          original = File.read(File.join(one, site[:file]))
          assert_equal code, original
          assert_equal Digest::SHA256.hexdigest(code), site[:sha256]
          edit = site[:edit]
          candidate = code.b.insert(edit[:byte_offset], edit[:insert]).force_encoding("UTF-8")
          replay = Substitutions.compare(code, candidate)
          assert replay[:verified]
          assert_equal site[:method], replay[:sites].fetch(0)[:method]
        end
      end
    end
  end

  def test_inventory_is_exhaustive
    with_app(<<~'CODE') do |root|
      def display(x)
        puts "#{x}-".gsub("-", "")
        x.gsub(":", "") { "x" }
        x.to_s.gsub(":", "")
        x.gsub!("a", "b")
      end
    CODE
      Dir.mkdir("#{root}/lib")
      File.write("#{root}/lib/extra.rb", "def extra; @x.gsub('x', 'y'); end")
      app = VerifiedChanges.discover(root, VerifiedChanges::GsubBang)
      assert_equal 2, app[:files]
      assert_equal 4, app[:calls]
      assert_equal({ outside_direct_return: 1, block: 1, method_result_receiver: 1,
                     receiver_not_interpolation: 1 }, app[:skipped])
    end
  end

  def test_incomplete_scan_does_not_report_zero
    with_app("def broken(") do |root|
      assert_raises(ArgumentError) { VerifiedChanges.report([root]) }
    end
    Dir.mktmpdir do |root|
      assert_raises(ArgumentError) { VerifiedChanges.report([root]) }
    end
  end
end
