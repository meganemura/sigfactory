# frozen_string_literal: true

require "test_helper"

# sigfactory untyped --if in a small plain project: which types a named
# condition gives, which conditions are never named, and that nothing of it
# is written.
class GrantedTest < Minitest::Test
  # Ruby runs a private `coerce` itself (`1 + basket`), so its parameter is
  # untyped though the one call in the text passes an Integer.
  BASKET = <<~'RUBY'
    class Basket
      def initialize(count) = @count = count
      def total = coerce(@count)
      def label = text(total)

      private

      def coerce(value) = value + 1
      def text(sum) = "sum #{sum}"
    end
    puts Basket.new(2).label
  RUBY

  def project(code, inferring: true)
    Dir.mktmpdir do |dir|
      FileUtils.mkdir_p([File.join(dir, "lib"), File.join(dir, "sig"), File.join(dir, "config")])
      File.write(File.join(dir, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n") if inferring
      File.write(File.join(dir, "Steepfile"), "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n")
      File.write(File.join(dir, "lib/sample.rb"), code)
      yield dir
    end
  end

  def rows(code)
    project(code) do |dir|
      status, out, err = Shop.sigfactory(dir, "untyped", "--if", "--json")
      assert_equal 0, status, err
      out.lines.map { JSON.parse(_1) }
    end
  end

  def written(dir) = Dir.glob(File.join(dir, "{sig,.sigfactory}/**/*.{rbs,json}")).reject { _1.include?("/cache/") }.to_h { [_1, File.binread(_1)] }

  def test_a_type_stands_beside_the_condition_it_needs
    project(BASKET) do |dir|
      status, out, err = Shop.sigfactory(dir, "untyped", "--if")
      assert_equal 0, status, err
      assert_equal <<~TEXT, out
        4 types, unless Ruby calls `coerce`
          Basket#coerce: Integer
          Basket#total: Integer
          Basket#coerce(value): Integer
          Basket#text(sum): Integer
      TEXT
    end
  end

  def test_nothing_of_it_is_written
    project(BASKET) do |dir|
      assert_equal 0, Shop.sigfactory(dir, "rbs").first
      before = written(dir)
      assert_equal 0, Shop.sigfactory(dir, "untyped", "--if").first
      assert_equal before, written(dir)
      assert_nil Sigfactory::Granted.run
    end
  end

  # A condition about a line of the project names the line, so that whoever
  # reads the list can look: this one does pass a nil.
  def test_a_condition_names_the_line_to_look_at
    assert_equal [[[":trim at lib/sample.rb:9 names it, and something may call it by that name"], { "Label#trim(text)" => "::String" }]],
                 rows(<<~'RUBY').map { _1.values_at("conditions", "types") }
                   class Label
                     def print = trim("a")

                     private

                     def trim(text) = [text]
                   end
                   class Till
                     def run(other) = other.send(:trim, nil)
                   end
                 RUBY
  end

  def test_what_the_apps_own_calls_and_params_may_do_is_no_condition
    ["another object's `trim` is called at app/models/till.rb:9 on a receiver the checker does not know",
     "a hash may hand it to note= by the name at app/controllers/notes_controller.rb:18"].each do |reason|
      refute Sigfactory::Granted::Run.new.tap { |run| run.start({}) }.ok?(reason, "Label#trim(text)")
    end
    assert_equal "Ruby calls `coerce`", Sigfactory::Granted.condition("Ruby itself may call a method named coerce, private or not")
  end

  def test_it_needs_types_from_bodies
    project(BASKET, inferring: false) do |dir|
      status, _out, err = Shop.sigfactory(dir, "untyped", "--if")
      assert_equal 2, status
      assert_match "infer_types", err
    end
  end
end
