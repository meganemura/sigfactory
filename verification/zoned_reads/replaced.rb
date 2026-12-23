# frozen_string_literal: true

# Ways the app's code puts another body behind a method of a zoned time, for
# the contract that types those methods by name (`created_at.hour` an
# Integer). Each way gets a method of its own to replace, so that several
# share one booted copy of the shop, and Ruby says in a process of its own
# whether the zoned time then gives another class. "WRONG" is a way that
# changes the class while sigfactory still writes the type.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby replaced.rb FOLDER
#
# ONLY, a pattern, picks ways by their names. A way that takes every type
# away hides the others of its app, so EACH=1 gives each an app of its own
# (about 12 seconds each), and SHARD=1/3 runs every third. FOLDER is new.
require "fileutils"
require "json"
require "open3"

PARTS = %w[year month day mday mon wday yday hour min sec usec nsec].freeze
ASKS = %w[past? future? today? tomorrow? yesterday? between?].freeze
UTC = %w[to_i to_f httpdate].freeze
ODD = "Module.new { def NAME(*) = :odd }"
Z = "ActiveSupport::TimeWithZone"
# Name => [the methods it may take, the code; `zoned` is a zoned time]
WAYS = {
  # On Time, in plain sight.
  "Time.prepend" => [PARTS, "Time.prepend(#{ODD})"], "a module's name" => [PARTS, "odd = #{ODD}\nTime.prepend(odd)"], "a splat of modules" => [PARTS, "Time.prepend(*[#{ODD}])"],
  "class_eval" => [PARTS, "Time.class_eval { def NAME = :odd }"], "class_eval of a list" => [PARTS, "[Time, Date].each { |one| one.class_eval { def NAME = :odd } }"],
  "a class in a local" => [PARTS, "one = Time\none.class_eval { def NAME = :odd }"], "the class of a time" => [PARTS, "Time.now.class.class_eval { def NAME = :odd }"],
  "the class of the time inside" => [PARTS, "zoned.time.class.define_method(:NAME) { :odd }"], "public_send" => [PARTS, "Time.public_send(:define_method, \"NAME\") { :odd }"],
  "alias_method" => [PARTS, "Time.alias_method :NAME, :zone"], "alias in a block" => [PARTS, "Time.class_eval { alias NAME zone }"], "a method of another" => [PARTS, "Time.define_method(:NAME, Time.instance_method(:zone))"],
  "attr_reader" => [PARTS, "Time.attr_reader :NAME"], "attr_accessor" => [PARTS, "Time.class_eval { attr_accessor :NAME }"], "delegate" => [PARTS, "Time.delegate :NAME, to: :zone, allow_nil: true, prefix: false rescue 1\nTime.class_eval { def zone = Struct.new(:NAME).new(:odd) }"],
  "def_delegator" => [PARTS, "Time.extend(Forwardable)\nTime.def_delegator :zone, :to_s, :NAME"], "class_attribute" => [PARTS, "Time.class_attribute :NAME"], "mattr_accessor" => [PARTS, "Time.mattr_accessor :NAME"],
  "cattr_reader" => [PARTS, "Time.class_eval { cattr_reader :NAME }"], "thread_mattr" => [PARTS, "Time.thread_mattr_accessor :NAME"], "a struct's method" => [PARTS, "Time.define_method(:NAME, &:zone)"],
  "redefine_method" => [PARTS, "Time.redefine_method(:NAME) { :odd }"], "silence_redefinition" => [PARTS, "Time.silence_redefinition_of_method(:NAME)\nTime.define_method(:NAME) { :odd }"],
  "a concern" => [PARTS, "odd = Module.new { extend ActiveSupport::Concern\n prepended { define_method(:NAME) { :odd } } }\nTime.prepend(odd)"],
  "a text of code" => [PARTS, "Time.class_eval \"def NAME = :odd\""], "a text with the name in it" => [PARTS, "name = \"NAME\"\nTime.class_eval \"def \#{name} = :odd\""], "a name in a list" => [PARTS, "%w[NAME].each { |name| Time.define_method(name) { :odd } }"],
  "a name in a constant" => [PARTS, "Time.define_method(ODD_NAME) { :odd }", "ODD_NAME = \"NAME\""], "a key of a hash" => [PARTS, "{ NAME: :odd }.each { |name, value| Time.define_method(name) { value } }"], "a name in two parts" => [PARTS, "Time.define_method([\"NAME\"[0], \"NAME\"[1..]].join) { :odd }"],
  "an include in Time" => [ASKS, "Time.include(#{ODD})"], "an include by a list" => [ASKS, "[#{ODD}].each { |one| Time.include(one) }"], "send include" => [ASKS, "Time.send(:include, #{ODD})"],
  "Calculations" => [ASKS - %w[between?], "DateAndTime::Calculations.class_eval { def NAME = :odd }"], "Calculations.prepend" => [ASKS - %w[between?], "DateAndTime::Calculations.prepend(#{ODD})"],
  "Comparable" => [%w[between?], "Comparable.class_eval { def between?(*) = :odd }"], "Comparable.prepend" => [%w[between?], "Comparable.prepend(#{ODD})"], "Comparable, included in" => [%w[between?], "Comparable.include(#{ODD})"],
  "Comparable <" => [%w[past?], "Comparable.class_eval { def <(_) = :odd }"], "Comparable >" => [%w[future?], "Comparable.prepend(Module.new { def >(_) = :odd })"], "Comparable ==" => [%w[today?], "Comparable.define_method(:==) { |_| :odd }"],
  "Date ==" => [%w[tomorrow?], "Date.prepend(Module.new { def ==(_) = :odd })"], "Date, included ==" => [%w[yesterday?], "Date.include(Module.new { def ==(_) = :odd })"], "Time <" => [%w[past?], "Time.include(Module.new { def <(_) = :odd })"],
  "Time.utc" => [%w[to_i], "Time.define_singleton_method(:utc) { |*| Struct.new(:to_i).new(:odd) }\nzoned = #{Z}.new(DateTime.now, Time.zone)"], "getlocal" => [%w[strftime], "Time.class_eval { def getlocal(*) = Struct.new(:zone) { def strftime(_) = :odd }.new }"],
  # On the zoned time and its class.
  "the zoned class" => [PARTS, "#{Z}.class_eval { def NAME = :odd }"], "its class, asked" => [PARTS, "zoned.class.define_method(:NAME) { :odd }"], "its class, prepended" => [PARTS, "zoned.class.prepend(#{ODD})"], "its class, delegate" => [PARTS, "#{Z}.delegate :NAME, to: :zone\nString.class_eval { def NAME = :odd }"],
  "one zoned time" => [PARTS, "def zoned.NAME = :odd"], "its singleton class" => [PARTS, "zoned.singleton_class.define_method(:NAME) { :odd }"], "class << it" => [PARTS, "class << zoned\n  def NAME = :odd\nend"], "it, extended" => [PARTS, "zoned.extend(#{ODD})"], "it, extended by a splat" => [PARTS, "zoned.extend(*[#{ODD}])"],
  "instance_eval" => [PARTS, "zoned.instance_eval { def NAME = :odd }"], "with_options" => [PARTS, "zoned.singleton_class.class_eval { attr_reader :NAME }"],
  # On the time inside.
  "the time inside" => [PARTS, "inside = zoned.time\ndef inside.NAME = :odd"], "the time inside, extended" => [PARTS, "zoned.time.extend(#{ODD})"], "the time inside, tapped" => [PARTS, "zoned.time.tap { |one| one.define_singleton_method(:NAME) { :odd } }"],
  "a time made odd ahead" => [UTC, "one = Time.now.utc\ndef one.NAME = :odd\nzoned = one.in_time_zone(\"Asia/Tokyo\")"], "a time handed to the zone" => [UTC, "one = Time.now.utc\none.extend(#{ODD})\nzoned = Time.zone.utc_to_local(one).in_time_zone rescue zoned\nzoned = #{Z}.new(one, Time.zone)"],
  "a class below Time" => [PARTS, "one = Class.new(Time) { def NAME = :odd }.utc(2026)\nzoned = #{Z}.new(nil, Time.zone, one)"], "a named class below Time" => [PARTS, "zoned = #{Z}.new(nil, Time.zone, OddTimeNUMBER.utc(2026))", "", "class OddTimeNUMBER < Time\n  def NAME = :odd\nend\n"],
  # The variables that hold the time.
  # A write of its variables by code that is not its own.
  "@time in a module included" => [PARTS, "#{Z}.include(Module.new { def shift_it = @time = Struct.new(:NAME).new(:odd) })\nzoned.shift_it"], "@time in a module of the app" => [PARTS, "#{Z}.include(OddTimeNUMBER)\nzoned.shift_it", nil, "module OddTimeNUMBER\n  def shift_it = @time = Struct.new(:NAME).new(:odd)\nend"], "@time in an extend" => [PARTS, "zoned.extend(OddTimeNUMBER)\nzoned.shift_it", nil, "module OddTimeNUMBER\n  def shift_it = @time = Struct.new(:NAME).new(:odd)\nend"],
  "@time in Object" => [PARTS, "OddTimeNUMBER\nzoned.shift_it", nil, "class OddTimeNUMBER\nend\nclass Object\n  def shift_it = @time = Struct.new(:NAME).new(:odd)\nend"], "@time at the top" => [PARTS, "OddTimeNUMBER\nzoned.send(:shift_it)", nil, "class OddTimeNUMBER\nend\ndef shift_it = @time = Struct.new(:NAME).new(:odd)"], "@time in a proc" => [PARTS, "zoned.instance_exec(&OddTimeNUMBER::GIVE)", nil, "class OddTimeNUMBER\n  GIVE = proc { @time = Struct.new(:NAME).new(:odd) }\nend"], "@time in a multiple write" => [PARTS, "zoned.instance_eval { @time, @other = Struct.new(:NAME).new(:odd), 1 }"], "@time, and a write" => [PARTS, "zoned.instance_eval { @time &&= Struct.new(:NAME).new(:odd) }"],
  "@time set" => [PARTS, "zoned.instance_variable_set(:@time, Struct.new(:NAME).new(:odd))"], "@time in instance_eval" => [PARTS, "zoned.instance_eval { @time = Struct.new(:NAME).new(:odd) }"], "@time in a method of the class" => [PARTS, "#{Z}.class_eval { def keep(one) = @time = one }\nzoned.keep(Struct.new(:NAME).new(:odd))"],
  "attr_writer :time" => [PARTS, "#{Z}.attr_writer :time\nzoned.time = Struct.new(:NAME).new(:odd)"], "@utc set" => [UTC, "zoned.instance_variable_set(:@utc, Struct.new(:NAME).new(:odd))"], "initialize again" => [PARTS, "one = Class.new(Time) { def NAME = :odd }.utc(2026)\nzoned.send(:initialize, nil, Time.zone, one)"],
  "init_with" => [PARTS, "one = Class.new(Time) { def NAME = :odd }.utc(2026)\nzoned.init_with({ \"utc\" => nil, \"zone\" => Time.zone, \"time\" => one })"], "marshal_load" => [UTC, "one = Time.now\ndef one.utc = Struct.new(:NAME, :utc?).new(:odd, true)\nzoned.marshal_load([one, \"UTC\", nil]) rescue 1"],
  # What the bodies call of the zoned time itself.
  "time" => [PARTS, "#{Z}.class_eval { def time = Struct.new(:NAME).new(:odd) }"], "utc" => [UTC, "#{Z}.prepend(Module.new { def utc = Struct.new(:NAME).new(:odd) })"], "time of one" => [PARTS, "zoned.define_singleton_method(:time) { Struct.new(:NAME).new(:odd) }"],
  "an offset" => [PARTS, "zoned = Time.current\nzoned.define_singleton_method(:incorporate_utc_offset) { |*| Struct.new(:NAME).new(:odd) }"], "Time#+" => [PARTS, "Time.class_eval { def +(_) = Struct.new(:NAME).new(:odd) }\nzoned = Time.current"],
  # In a file that the boot reads.
  "an initializer" => [PARTS, "", "", nil, "Time.prepend(#{ODD})\n"], "an initializer on the class" => [PARTS, "", "", nil, "#{Z}.class_eval { def NAME = :odd }\n"], "an initializer, on load" => [PARTS, "", "", nil, "ActiveSupport.on_load(:active_record) { Time.prepend(#{ODD}) }\n"],
  "an initializer, include" => [ASKS, "", "", nil, "Time.include(#{ODD})\n"], "to_prepare" => [PARTS, "", "", nil, "Rails.application.config.to_prepare { Time.class_eval { def NAME = :odd } }\n"],
}.freeze
# These take the types of every method away, so each needs an app of its own.
ALONE = /@time|@utc|attr_writer :time|^time$|^utc$|time of one|an offset|Time#\+|Time\.utc|initialize again|init_with|marshal_load|below Time|made odd|handed to the zone|hash|two parts/
CLASSES = Hash.new("Integer").merge("to_f" => "Float", "httpdate" => "String", "strftime" => "String", **ASKS.to_h { [_1, "bool"] }).freeze

root = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
raise "#{root} is there" if File.exist?(root)

FileUtils.mkdir_p(root)
batches = [] #: Array[Hash[Symbol, untyped]]
alone = ->(name) { ENV["EACH"] == "1" || name.match?(ALONE) }
shard, shards = ENV.fetch("SHARD", "1/1").split("/").map(&:to_i)
picked = WAYS.select { |name, _| name.match?(ENV.fetch("ONLY", "")) }.each_slice(shards).filter_map { _1[shard - 1] }
picked.each do |name, (methods, _)|
  batch = batches.find { |one| !one[:alone] && !alone.call(name) && (methods - one[:ways].values).any? } || { alone: alone.call(name), ways: {} }.tap { batches << _1 }
  batch[:ways][name] = (methods - batch[:ways].values).first
end
counts = Hash.new(0)
batches.each_with_index do |batch, number|
  app = File.join(root, number.to_s)
  system("cp", "-a", ENV.fetch("SHOP"), app) or raise
  batch[:ways].each_with_index do |(name, method), at|
    _, code, constant, other, boot = WAYS.fetch(name)
    text = ->(source) { source.to_s.gsub("NAME", method).gsub("NUMBER", at.to_s).gsub('\#', "#").gsub("ODD_#{method}", "ODD_NAME") }
    File.write(File.join(app, "app/models/odd#{at}.rb"), "class Odd#{at}\n  #{text.(constant)}\n  def self.go(zoned)\n#{text.(code).gsub(/^/, "    ")}\n    zoned.#{method}#{{ "between?" => "(1.day.ago, Time.current)", "strftime" => "(\"%F\")" }[method]}\n  end\nend\n")
    File.write(File.join(app, "app/models/odd_time#{at}.rb"), text.(other)) if other
    File.write(File.join(app, "config/initializers/odd#{at}.rb"), text.(boot)) if boot
  end
  File.write(File.join(app, "go.rb"), <<~R)
    #{batch[:ways].size}.times do |at|
      reader, writer = IO.pipe
      pid = fork do
        $stderr.reopen(File::NULL)
        value = begin; Object.const_get("Odd\#{at}").go(Time.current); rescue Exception => error; error; end
        writer.write(value.class.name.to_s)
        exit!(0)
      end
      writer.close
      puts "RUBY \#{at} \#{reader.read}"
      Process.wait(pid)
    end
  R
  log, = Open3.capture2e({ "BUNDLE_GEMFILE" => nil, "BUNDLER_VERSION" => nil, "RAILS_ENV" => "test" }, "bin/rails", "runner", "go.rb", chdir: app)
  FileUtils.rm_f(File.join(app, "go.rb"))
  gave = log.scan(/^RUBY (\d+) (.*)$/).to_h { |at, type| [at.to_i, type] }
  warn log.lines.last(6).join if gave.size < batch[:ways].size
  said, = Open3.capture2e({ "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => "scarp", "BUNDLER_VERSION" => nil }, "bundle", "exec", "ruby", "-W0", "-I#{tree}/lib", "#{tree}/exe/sigfactory", "rbs", chdir: app)
  file = File.join(app, "sig/sigfactory/active_support/time_with_zone.rbs")
  signatures = File.exist?(file) ? File.read(file) : said.lines.last(4).join
  others = PARTS.count { |one| signatures.match?(/def #{one}: \(\) -> ::Integer/) }
  batch[:ways].each_with_index do |(name, method), at|
    type = signatures[/^  def #{Regexp.escape(method)}: (.*)$/, 1].to_s.split(" -> ").last.to_s.delete_prefix("::")
    same = CLASSES[method] == "bool" ? %w[TrueClass FalseClass].include?(gave[at]) : gave[at] == CLASSES[method]
    typed = type == CLASSES[method]
    verdict = typed ? (same ? "right" : "WRONG") : same ? "lost" : "fine"
    counts[verdict] += 1
    puts format("%-6s %-30s %-10s %-9s Ruby: %-14s (%d parts typed)", verdict, name, method, type, gave[at], others)
  end
  $stdout.flush
  FileUtils.rm_r(app) unless ENV["KEEP"]
end
p counts
