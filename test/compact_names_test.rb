# frozen_string_literal: true

require "test_helper"

# `module Customer::Robot` opens Robot without opening Customer, so in its
# body `Robot` is the one at the top. Ruby says NameError on each line that
# stays refused.
class CompactNamesTest < Minitest::Test
  FILES = {
    "app/models/robot.rb" => "module Robot\n  LIMIT = 3\n  HELD = 4\n  private_constant :HELD\nend\n",
    "app/jobs/robot/call_job.rb" => "class Robot::CallJob < ActiveJob::Base\n  def perform(name) = name\nend\n",
    "app/models/customer/robot.rb" => <<~RUBY,
      module Customer::Robot
        extend ActiveSupport::Concern

        def deliver
          Robot::CallJob.perform_later("a")
          Robot::LIMIT
          Robot::CalJob.perform_later("a")
        end
      end
    RUBY
    "app/models/vendor.rb" => <<~RUBY,
      class Vendor
        module Robot
          def deliver = Robot::CallJob.perform_later("a")
        end
      end
    RUBY
    "app/models/desk.rb" => "class Desk\nend\n",
    "app/models/desk/robot.rb" => "class Desk::Robot < Desk::Machine\n  def deliver = Robot::CallJob.perform_later(\"a\")\nend\n",
    "app/models/desk/machine.rb" => "class Desk::Machine\n  module Robot; end\nend\n",
    "app/models/crate.rb" => "class Crate\nend\n",
    "app/models/crate/robot.rb" => <<~RUBY,
      class Crate::Robot
        def self.deliver = Robot::CallJob.perform_later("a")

        class << self
          Robot = Class.new
          def send = Robot::CallJob.perform_later("a")
        end
      end
    RUBY
    "app/models/bench.rb" => "class Bench\nend\n",
    "app/models/bench/robot.rb" => <<~RUBY,
      class Bench::Robot
        Robot = Class.new
        private_constant :Robot
        def self.deliver = Robot::CallJob.perform_later("a")
      end
    RUBY
    "app/models/kiosk.rb" => <<~RUBY,
      class Kiosk
        class Stand
          Robot = Class.new
          private_constant :Robot
        end
      end
    RUBY
    "app/models/kiosk/robot.rb" => <<~RUBY,
      class Kiosk::Robot < Kiosk::Stand
        def deliver = Robot::CallJob.perform_later("a")
      end
    RUBY
    "app/models/booth.rb" => "class Booth\nend\n",
    "app/models/booth/robot.rb" => <<~RUBY
      class Booth::Robot
        include Module.new { const_set(:Robot, Class.new) }
        def deliver = Robot::CallJob.perform_later("a")
        def self.held = ::Robot::LIMIT + Robot::HELD + Robot::String.new.size
      end
    RUBY
  }.freeze

  def test_a_body_with_a_compact_name_reads_the_constant_at_the_top
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      FILES.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", *FILES.keys)
      assert_equal ["bench/robot.rb:4 CallJob", "booth/robot.rb:3 CallJob", "booth/robot.rb:4 HELD", "booth/robot.rb:4 String", "crate/robot.rb:5 Robot", "crate/robot.rb:6 CallJob", "customer/robot.rb:7 CalJob", "desk/robot.rb:2 CallJob", "kiosk/robot.rb:2 CallJob", "vendor.rb:3 CallJob"],
                   out.lines.filter_map { |line| line.match(%r{models/([\w/]+\.rb:\d+):.*constant: `(\w+)`}) { "#{_1[1]} #{_1[2]}" } }.sort, out + err
    end
  end

  # `Robot` alone in the body is the one at the top as well.
  def test_a_body_reads_its_own_last_name_at_the_top
    Shop.require!(self)
    files = {
      "app/models/robot.rb" => "module Robot\n  def self.start(name) = name\nend\n",
      "app/models/customer/math.rb" => "module Customer::Math\n  def self.go = Math.sqrt(4)\n  class << self\n    def begin = Math.sqrt(4)\n    def misspelled = Math.srqt(4)\n  end\nend\n",
      "app/models/order/robot.rb" => "module Order::Robot\n  module Robot\n  end\n  def self.go = Robot.start(\"a\")\nend\n",
      "app/models/vendor/robot.rb" => "module Vendor::Robot\n  def self.go = Robot.start(\"a\")\nend\n",
      "app/models/vendor.rb" => "module Vendor\nend\n",
      "script/parts.rb" => "module Vendor\n  module Robot\n    class Robot\n    end\n  end\nend\n"
    }
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      files.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline", *files.keys.grep(%r{\Aapp/}))
      assert_equal %w[customer/math.rb:5 order/robot.rb:4 vendor/robot.rb:2], out.lines.filter_map { _1[%r{models/([\w/]+\.rb:\d+):}, 1] }.sort, out + err
    end
  end

  def test_a_body_that_may_hold_the_name_is_left
    edits = ->(text, held: false) { Sigfactory::CompactNames.edits(Prism.parse(text).value) { |path, name| path == "Customer::Robot" && name == "Robot" && held }.size }
    assert_equal 3, edits.("module Customer::Robot\n  extend self\n  def stop = Robot.go\n  def go = Robot.go(Robot::LIMIT.size)\nend\n")
    ["Robot = 1", "class Robot; end", "module Robot; end", "include Later", "const_set(name, 1)", "Robot ||= 1", "self::Robot = 1", "class self::Robot; end", "extend Later", "send(:include, Later)", "module_eval(TEXT)", "autoload :Robot, TEXT", "X = include(Later)", "def self.fill = const_set(NAME, 1)", "class << self; extend Later; end", "class << self; Robot = 1; end", "go", "class << Other; end", "KIND = Robot = 1", "KIND = (Robot ||= 1)", "KIND = (self::Robot, other = 1, 2)", "Row = Struct.new(:a) do\n class Robot; end\n end", "class << self; KIND = Robot = 1; end", "included { 1 }"].each { assert_equal 0, edits.("module Customer::Robot\n  #{_1}\n  def go = Robot.go\nend\n"), _1 }
    assert_equal 1, edits.("module Customer::Robot\n  LIST = [1, File.join(\"a\")].freeze\n  class << self\n    Row = Struct.new(:a)\n    attr_reader :a\n    alias b a\n    private def go = Robot.go\n  end\nend\n")
    assert_equal 0, edits.("module Customer::Robot\n  def go = Robot.go\nend\n", held: true)
    ["Customer::Robot::Robot = 1", "Customer::Robot.include Later", "Customer::Robot.const_set(:Robot, 1)", "Robot.extend(Later)"].each { assert_match Sigfactory::CompactNames.from_outside("Robot"), _1 }
    ["Customer::Robot.go", "Robot::Row.extended?", "MyRobot.include Later"].each { refute_match Sigfactory::CompactNames.from_outside("Robot"), _1 }
    assert_empty Sigfactory::CompactNames.edits(Prism.parse("module Robot\n  Robot.go\nend\nclass A::Robot\n  Robot.go\nend\n").value) { flunk }
  end

  def test_a_second_body_can_give_the_module_a_private_constant
    first = "module Customer::Robot; def self.start = Robot.go; end"
    other = "later do; class Customer; module Robot; Robot = Stopper; private_constant :Robot; end; end; end"
    refute Sigfactory::CompactNames.reopened?([first], "Robot")
    assert Sigfactory::CompactNames.reopened?([first, other], "Robot")
    assert Sigfactory::CompactNames.reopened?([first, "Customer::Robot.const_set(:Robot, Stopper)"], "Robot")
    [
      "target = Customer::Robot; target.const_set(:Robot, String)",
      "(Customer::Robot).const_set(:Robot, String)",
      "Customer::Robot:: Robot = String",
      "Customer::Robot.tap { _1.const_set(:Robot, String) }",
      "target = Customer::Robot; target.include Other",
      "target.const_set(computed, String)",
      "target.send(:const_set, :Robot, String)",
      "target.module_eval { include Other }"
    ].each { assert Sigfactory::CompactNames.reopened?([first, _1], "Robot"), _1 }
  end
end
