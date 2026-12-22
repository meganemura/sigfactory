require "test_helper"
class LostCount < Minitest::Test
  def test_short
    src = <<~SRC
      module Short
        refine Integer do
          def times = 1.upto(1)
        end
        refine Array do
          def map(&block) = super.first(1)
        end
      end
      class ListsTest < ActiveSupport::TestCase
        using Short
        def test_times
          a, b = 2.times.map { Order.first! }
          b.status
        end
        def test_map
          c, d = [1, 2].map { Order.first! }
          d.status
        end
      end
    SRC
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "test/models/lists_test.rb"), src)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      script = <<~RUBY
        require_relative "config/environment"
        require "active_support/test_case"
        require_relative "test/models/lists_test"
        def Order.first! = Order.new
        %w[test_times test_map].each do |name|
          begin
            ListsTest.new(name).public_send(name)
            abort "expected nil"
          rescue NoMethodError => e
            raise unless e.name == :status && e.receiver.nil?
            puts name
          end
        end
      RUBY
      stdout, stderr, result = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: dir) }
      assert result.success?, stderr
      assert_equal %w[test_times test_map], stdout.lines.map(&:strip).grep(/^test_/)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      puts err.lines.first(2)
      puts out.lines.grep(/lists_test/)
      assert_equal [13,17], out.lines.grep(%r{\Atest/models/lists}).map { _1[/:(\d+):/, 1].to_i }.intersection([13,17]).sort
    end
  end
end
