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
end
