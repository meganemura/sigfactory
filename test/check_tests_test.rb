# frozen_string_literal: true

require "test_helper"

# The check_tests switch of config/sigfactory.rb: the checker reads test/
# and spec/ in the target that checks app/, from the Steepfile's text, and
# the Steepfile on disk stays as the app wrote it.
class CheckTestsTest < Minitest::Test
  STEEPFILE = <<~RUBY
    # frozen_string_literal: true

    target :app do
      signature "sig"
      check "app"
    end
  RUBY

  PROBE = <<~RUBY
    # frozen_string_literal: true

    require "test_helper"

    class ProbeTest < ActiveSupport::TestCase
      test "a misspelled column" do
        Order.where(statsu: "pending")
      end
    end
  RUBY

  def test_forwarded_block_in_a_test_helper
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), STEEPFILE)
      # The shop normally delegates missing methods. Leave that out of
      # this copy so the source can prove the box has no implicit to_ary.
      %w[line_item comment].each do |model|
        path = File.join(dir, "app/models/#{model}.rb")
        File.write(path, File.readlines(path).reject { _1.include?("delegate_missing_to") }.join)
      end
      File.write(File.join(dir, "app/services/parcel_box.rb"), <<~RUBY)
        class ParcelBox
          def self.open
            box = new
            yield box
          end

          def label = "fragile"
          def read(key) = key
        end
      RUBY
      File.write(File.join(dir, "test/models/probe_test.rb"), <<~RUBY)
        require "test_helper"

        class ProbeTest < ActiveSupport::TestCase
          test "the box" do
            with_box { |box| box.missing_label }
            with_box { |box| box.read }
            ParcelBox.open { |box| box.missing_label }
            ParcelBox.open { |box| box.read }
          end

          private

          def with_box
            Tempfile.create(["box", ".txt"]) do |file|
              file.write("contents")
              ParcelBox.open { yield it }
            end
          end
        end
      RUBY
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\nSigfactory.infer_types = true\n", mode: "a")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_includes out, "missing_label", out + err
      assert_equal %w[5 6 7 8], out.scan(%r{^test/models/probe_test\.rb:(\d+):}).flatten.sort, out + err
      sig = File.read(File.join(dir, "sig/sigfactory/parcel_box.rbs"))
      assert_match(/def self\.open: .*\{ \(::ParcelBox\)/, sig)
      probe = Dir[File.join(dir, "sig/sigfactory/**/probe_test.rbs")].map { File.read(_1) }.join
      assert_match(/def with_box: .*\{ \(::ParcelBox\)/, probe)
    end
  end

  def test_the_switch_checks_the_tests_in_the_target_that_checks_app
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), STEEPFILE)
      File.write(File.join(dir, "test/models/probe_test.rb"), PROBE)

      _, off, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty off.lines.grep(%r{\Atest/}), off

      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      _, on, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["test/models/probe_test.rb:7:"], on.lines.grep(%r{\Atest/}).map { _1[/\A[^:]+:\d+:/] }, on
      assert_includes on, "statsu"
      status, _, err = Shop.sigfactory(dir, "checked", "--frozen", "tmp/checked")
      assert_equal 0, status, err
      assert_includes File.read(File.join(dir, "tmp/checked/Steepfile")), 'check("test", "db")'
      assert_equal STEEPFILE, File.read(File.join(dir, "Steepfile"))
      assert Sigfactory::Facts.load(File.join(dir, ".sigfactory/facts.json")).check_tests
    end
  end

  # With the types from the code on, a call in a test or a Rake task gives a
  # parameter its type as a call in app/ does, and the check still says
  # nothing of those files' own lines.
  def test_the_rounds_read_the_calls_of_the_tests_and_the_tasks
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), STEEPFILE)
      File.write(File.join(dir, "app/services/stamp.rb"), <<~RUBY)
        class Stamp
          def initialize(size, label)
            @size = size
            @label = label
          end
        end
      RUBY
      File.write(File.join(dir, "test/models/probe_test.rb"), PROBE.sub("Order.where(statsu: \"pending\")", "\\0\n    Stamp.new(3, \"gift\")"))
      FileUtils.mkdir_p(File.join(dir, "lib/tasks"))
      File.write(File.join(dir, "lib/tasks/stamps.rake"), "task(:stamps) { Stamp.new(4, :gift) }\n")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n", mode: "a")

      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty out.lines.grep(%r{\A(test|lib/tasks)/}), out
      assert_includes File.read(File.join(dir, "sig/sigfactory/stamp.rbs")), "def initialize: (::Integer size, ::String | ::Symbol label)"
      _, _, err = Shop.sigfactory(dir, "check", "--no-baseline", "test/models/probe_test.rb")
      assert_includes err, "test/models/probe_test.rb: the check reads no file here"
    end
  end

  # A def at the top of a file the tests load is a private method of
  # Object, so a test that calls it is no check line.
  def test_a_def_at_the_top_of_a_test_file_answers_the_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), STEEPFILE)
      File.write(File.join(dir, "test/models/probe_test.rb"), <<~RUBY)
        require "test_helper"

        def pending_order(note)
          Order.new(note: note)
        end

        class ProbeTest < ActiveSupport::TestCase
          test "a helper at the top" do
            pending_order("gift")
            missing_helper
          end
        end
      RUBY
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")

      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["test/models/probe_test.rb:10:"], out.lines.grep(%r{\Atest/}).map { _1[/\A[^:]+:\d+:/] }, out
      assert_includes out, "missing_helper"
    end
  end

  # A test below ActionView::TestCase calls the helper it tests: Action
  # View includes the module the class name gives, or the one `tests`
  # names, and nothing for a name no module answers.
  # `rails/test_help` mixes the fixtures into the class of the tests, and
  # the app's boot does not load that file.
  def test_the_class_of_the_tests_takes_the_fixtures
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "test/fixtures_test.rb"), <<~RUBY)
        require "test_helper"

        class ActiveSupport::TestCase
          fixtures :all
          fixtrues :all
        end

        class FixturesTest < ActiveSupport::TestCase
          self.use_transactional_tests = false
          self.use_transactoinal_tests = false
          set_fixture_class orders: Order
        end

        Order.fixtures(:all)
        class QueryTest < ActiveSupport::TestCase
          def test_queries
            assert_no_queries { 1 }
            assert_no_queries_match(/SELECT/) { 1 }
            assert_no_query_match(/SELECT/) { 1 }
          end
        end
      RUBY
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err

      # Change only the load path, keeping the same literal requires.
      # The previous reflection must not survive this edit.
      helper = File.join(dir, "test/test_helper.rb")
      # With -Ilib:test even the entry point can be a different file.
      other = File.join(dir, "lib/test_helper.rb")
      FileUtils.mkdir_p(File.dirname(other))
      File.write(other, "require_relative '../config/environment'\nrequire 'active_support/test_case'\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 17 18 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err
      File.rename(other, File.join(dir, "other.rb"))

      # With ruby -Itest the test directory already precedes the gems.
      shadow = File.join(dir, "test/active_record/testing/query_assertions.rb")
      FileUtils.mkdir_p(File.dirname(shadow))
      File.write(shadow, "module ActiveRecord::Assertions; module QueryAssertions; end; end\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 17 18 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err

      File.rename(shadow, File.join(dir, "unused.rb"))
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err

      preamble = File.read(helper)
      support = File.join(dir, "lib/test_support.rb")
      File.write(helper, preamble + "\nrequire_relative '../lib/test_support'\n")
      File.write(support, "class ActiveSupport::TestCase; undef_method :assert_no_queries; end\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 17 18 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err

      # Only the support file changes. Reuse neither decision on the
      # strength of the same literal requires in the helper.
      File.write(support, "class ActiveSupport::TestCase; def other = 1; end\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err
      File.write(support, "class ActiveSupport::TestCase; alias_method :assert_no_queries, :to_s; end\n")
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 17 18 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err
      File.write(support, "")
      File.write(helper, preamble)

      fake = File.join(dir, "fake/active_record/testing")
      FileUtils.mkdir_p(fake)
      File.write(File.join(fake, "query_assertions.rb"), "module ActiveRecord::Assertions; module QueryAssertions; end; end\n")

      # The test file can change lookup before entering the helper too.
      test = File.join(dir, "test/fixtures_test.rb")
      original = File.read(test)
      File.write(test, '$LOAD_PATH.unshift(File.expand_path("../fake", __dir__))' + "\n" + original)
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[6 11 15 18 19 20], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err

      File.write(test, original)
      File.write(helper, File.read(helper).sub('require "rails/test_help"', <<~CODE))
        $LOAD_PATH.unshift(File.expand_path("../fake", __dir__))
        require "rails/test_help"
      CODE
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal %w[5 10 14 17 18 19], out.lines.filter_map { _1[%r{\Atest/fixtures_test\.rb:(\d+):}, 1] }, out + err
    end
  end

  def test_a_view_test_calls_the_helper_it_tests
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), STEEPFILE)
      FileUtils.mkdir_p(File.join(dir, "test/helpers"))
      File.write(File.join(dir, "test/helpers/money_helper_test.rb"), <<~RUBY)
        require "test_helper"

        class MoneyHelperTest < ActionView::TestCase
          test "by name" do
            amount(5)
          end
        end

        class PricesTest < ActionView::TestCase
          tests MoneyHelper

          test "named by tests" do
            amount(5)
          end
        end

        class ReceiptsTest < ActionView::TestCase
          test "no module of this name" do
            amount(5)
          end
        end
      RUBY
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")

      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["test/helpers/money_helper_test.rb:19:"], out.lines.grep(%r{\Atest/}).map { _1[/\A[^:]+:\d+:/] }, out
    end
  end

  # A test that mixes the helper in itself is no view, which the signature
  # sigfactory writes for the helper asks of it. That names no mistake of the
  # app; one in a signature of the app's own does.
  def test_a_test_that_mixes_a_view_helper_in_is_not_refused_for_it
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "test/included_helper_test.rb"), <<~RUBY)
        require "test_helper"

        class IncludedHelperTest < ActionView::TestCase
          include MoneyHelper

          test "a right call and a misspelled one" do
            amount(5)
            amuont(5)
          end
        end

        class Totals
        end
      RUBY
      File.write(File.join(dir, "sig/totals.rbs"), "class Totals\n  include MoneyHelper\nend\n")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")

      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      found = out.lines.filter_map { _1[/\A(\S+?:\d+):/, 1] if _1.match?(/included_helper|totals/) }.uniq
      assert_equal ["sig/totals.rbs:2", "test/included_helper_test.rb:8"], found, out + err
    end
  end

  # With two targets that check app/, the tests could be read with the
  # signatures of either, so neither reads them, and untyped says why.
  def test_no_target_reads_the_tests_when_two_check_app
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.write(File.join(dir, "Steepfile"), <<~RUBY)
        target :models do
          signature "sig"
          check "app/models"
        end

        target :rest do
          signature "sig"
          check "app/mailers", "app/services"
        end
      RUBY
      File.write(File.join(dir, "test/models/probe_test.rb"), PROBE)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")

      _, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_empty out.lines.grep(%r{\Atest/}), out
      _, listed, = Shop.sigfactory(dir, "untyped")
      assert_includes listed.lines, "Steepfile test/ and spec/: targets models and rest each check app/, so the checker does not read the tests although check_tests is on\n", listed
    end
  end

  # What a test helper's require mixes into a class that was there before
  # it, as Mocha mixes its stubs into Object, holds in the tests only: the
  # tests get a target of their own that reads it, and app/ still does
  # not. Reflect finds it by requiring the helper's gem; a stand-in for
  # such a gem's facts goes into the facts here, since no gem in the
  # shop's bundle mixes into a class when it is required.
  def test_what_a_test_helper_mixes_in_reaches_the_tests_and_not_the_app
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      original = Sigfactory::Init.steepfile(%w[app], [])
      File.write(File.join(dir, "Steepfile"), original)
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.check_tests = true\n", mode: "a")
      File.write(File.join(dir, "app/models/stubbed.rb"), "class Stubbed\n  def self.total = Order.new.stubs(:total)\nend\n")
      File.write(File.join(dir, "test/models/stubbed_test.rb"), "class StubbedTest\n  def self.total = Order.new.stubs(:total)\nend\n")
      File.write(File.join(dir, "test/test_helper.rb"), "require \"stubbing\"\n", mode: "a")
      status, _, err = Shop.sigfactory(dir, "facts")
      assert_equal 0, status, err
      facts_path = File.join(dir, ".sigfactory/facts.json")
      facts = JSON.parse(File.read(facts_path))
      stubbing = { "name" => "Stubbing", "kind" => "module", "superclass" => nil, "includes" => [], "extends" => [], "self_type" => "BasicObject", "constants" => [],
                   "defined_methods" => [{ "name" => "stubs", "singleton" => false, "visibility" => "public", "parameters" => [%w[req name]] }],
                   "record" => nil, "url_helpers" => nil, "generated_methods" => [], "mailer_actions" => [], "mailer_prefixes" => [], "prepends" => [], "gem_methods" => [], "runs_around" => [] }
      patch = { "name" => "Object", "kind" => "class", "library" => nil, "includes" => ["Stubbing"], "extends" => [], "prepends" => [], "methods" => [], "library_methods" => [],
                "ruby" => true, "ancestors" => %w[Object Kernel BasicObject], "superclasses" => %w[Object BasicObject], "extended" => %w[Kernel] }
      # A module on Array beside the app's own array.rbs, which holds what a
      # contract types on a method that Array inherits.
      listing = stubbing.merge("name" => "Listing", "self_type" => nil)
      lists = patch.merge("name" => "Array", "includes" => ["Listing"], "ancestors" => %w[Array Enumerable Object Kernel BasicObject], "superclasses" => %w[Array Object BasicObject])
      required = facts["test_libraries"].find { _1["feature"] == "stubbing" }
      required.merge!("gem" => "stubbing", "skipped" => nil, "named" => [{ "library" => "stubbing", "namespace" => stubbing, "app_methods" => [] }, { "library" => "stubbing", "namespace" => listing, "app_methods" => [] }], "patches" => [patch, lists])
      File.write(facts_path, JSON.generate(facts))
      # An incomplete namespace would make the next check discard the patch.
      Sigfactory::Facts.load(facts_path)

      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["app/models/stubbed.rb:2:"], out.lines.grep(/stubbed/).map { _1[/\A[^:]+:\d+:/] }, [out, err].join("\n")
      assert_includes out, "does not have method `stubs`"
      assert_equal "class ::Object\n  include ::Stubbing\nend\n", File.read(File.join(dir, "sig/sigfactory/_tests/object.rbs")).lines.drop(1).join
      assert_equal "class ::Array[unchecked out E]\n  include ::Listing\nend\n", File.read(File.join(dir, "sig/sigfactory/_tests/array.rbs")).lines.drop(1).join
      assert_includes File.read(File.join(dir, "sig/sigfactory/array.rbs")), "def compact_blank: () -> ::Array[untyped]\n"
      assert_equal original, File.read(File.join(dir, "Steepfile"))
    end
  end
end
