# frozen_string_literal: true

# Jobs, channels, connections, and writers in one booted copy of the fixture shop: which of their
# methods become void, and what `sigfactory check` then says. Each class has its own place that
# reads the value, or none ("right"). From a checkout with the rule, in its bundle:
#   ruby -Itest -Ilib shop_forms.rb [scarp|steep]
ENV["SIGFACTORY_CHECKER"] = ARGV.shift || "scarp"
require "test_helper"
BODY = "Rails.logger.info(id)"
JOB = ->(name, more = "", above: "ActiveJob::Base") { "class #{name} < #{above}\n  def perform(id) = #{BODY}\n#{more}end\n" }
FILES = {
  "app/jobs/right_job.rb" => JOB.("RightJob"),
  "app/jobs/opt_job.rb" => JOB.("OptJob", "  def self.go = OptJob.set(queue: :low).perform_now(1).to_s\n"),
  "app/jobs/hand_job.rb" => JOB.("HandJob", "  def self.start = HandUse.new.go(new(1))\n"),
  "app/models/hand_use.rb" => "class HandUse\n  def go(job) = job.perform_now.to_s\nend\n",
  "app/jobs/kind_job.rb" => JOB.("KindJob", "  def self.start = KindUse.new.go(KindJob)\n"),
  "app/models/kind_use.rb" => "class KindUse\n  def go(kind) = kind.perform_now(1).to_s\nend\n",
  "app/jobs/set_job.rb" => JOB.("SetJob", "  set_callback(:perform, :around) { |_, block| Rails.logger.info(block.call) }\n"),
  "app/jobs/top_job.rb" => JOB.("TopJob"),
  "app/jobs/low_job.rb" => "class LowJob < TopJob\n  def self.go = LowJob.perform_now(1).to_s\nend\n",
  "app/jobs/slow_job.rb" => JOB.("SlowJob"),
  "app/jobs/fast_job.rb" => "FastJob = Class.new(SlowJob)\n",
  "app/models/fast_use.rb" => "class FastUse\n  def go = FastJob.perform_now(1).to_s\nend\n",
  "app/jobs/loud_job.rb" => JOB.("LoudJob", "  prepend LoudRuns\n"),
  "app/models/concerns/loud_runs.rb" => "module LoudRuns\n  def perform_now = Rails.logger.info(super)\nend\n",
  "app/jobs/first_job.rb" => JOB.("FirstJob", "  def self.go = new.perform(1).to_s\n"),
  "app/jobs/last_job.rb" => JOB.("LastJob", "  def self.go\n    given = new.perform_now\n    given.to_s\n  end\n"),
  "app/channels/right_channel.rb" => "class RightChannel < ActionCable::Channel::Base\n  def present(id) = #{BODY}\n  def subscribed\n    id = 1\n    #{BODY}\n  end\nend\n",
  "app/channels/read_channel.rb" => "class ReadChannel < ActionCable::Channel::Base\n  def asked(id) = #{BODY}\n  def self.go(link) = new(link, \"a\").asked(1).to_s\n  def subscribed\n    id = asked(1)\n    #{BODY}\n  end\nend\n",
  "app/channels/below_channel.rb" => "class BelowChannel < RightChannel\n  def present(id) = super.to_s\nend\n",
  "app/channels/right_connection.rb" => "class RightConnection < ActionCable::Connection::Base\n  def connect\n    id = 1\n    #{BODY}\n  end\nend\n",
  "app/channels/read_connection.rb" => "class ReadConnection < ActionCable::Connection::Base\n  def connect\n    id = 1\n    #{BODY}\n  end\n  def again = connect.to_s\nend\n",
  "app/models/right_write.rb" => "class RightWrite\n  def word=(id)\n    #{BODY}\n  end\n  def go = (self.word = \"a\").upcase\n  def also = say(self.word = \"a\")\n  def say(one) = one.upcase\nend\n",
  "app/models/read_write.rb" => "class ReadWrite\n  def term=(id)\n    #{BODY}\n  end\n  def go = send(:term=, \"a\").to_s\n  def also = self.term = \"b\"\nend\n",
  "app/models/upper_write.rb" => "class UpperWrite\n  def side=(id)\n    #{BODY}\n  end\n  def go = self.side = \"a\"\nend\n",
  "app/models/lower_write.rb" => "class LowerWrite < UpperWrite\n  def side=(id)\n    given = super\n    Rails.logger.info(given.to_s)\n  end\nend\n",
  "app/models/list_write.rb" => "class ListWrite\n  def []=(key, id)\n    #{BODY}\n  end\n  def go = (self[1] = \"a\").upcase\n  def also = self.[]=(1, \"a\").to_s\nend\n",
  "app/models/key_write.rb" => "class KeyWrite\n  def side_word=(id)\n    #{BODY}\n  end\n  def go = (self.side_word ||= \"a\").upcase\n  def side_word = @side_word\n  def also = (self.side_word += \"b\").upcase\nend\n"
}.freeze
Dir.mktmpdir do |root|
  Shop.copy(root, database: true)
  File.write(File.join(root, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
  config = File.join(root, "config/application.rb")
  File.write(config, File.read(config).sub('require "rails"', "require \"rails\"\nrequire \"action_controller/railtie\"\nrequire \"active_job/railtie\"\nrequire \"action_cable/engine\""))
  FILES.each { |path, text| FileUtils.mkdir_p(File.dirname(File.join(root, path))) && File.write(File.join(root, path), text) }
  _, out, err = Shop.sigfactory(root, "rbs")
  puts out.lines.grep(/void/), err.lines.last(5)
  FILES.each_key do |path|
    file = File.join(root, "sig/sigfactory", path.split("/").last.sub(/rb\z/, "rbs"))
    puts "#{path}: #{File.exist?(file) ? File.read(file).scan(/^\s*(?:private )?def (\S+): (.*)$/).map { |name, type| "#{name} #{type[/-> (.*)\z/, 1]}" }.join(", ") : "none"}"
  end
  _, out, err = Shop.sigfactory(root, "check")
  mine = FILES.keys.map { _1.split("/").last }
  puts "-- check", (out + err).lines.select { |line| mine.any? { line.include?(_1) } }
end
exit!(0)
