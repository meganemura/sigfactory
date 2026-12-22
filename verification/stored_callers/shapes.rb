# frozen_string_literal: true

# Which callers of a constructor `sigfactory check` flags once its parameter
# has an interface. The answer is the lines that the check adds, since a
# finding also stands where no call shows an argument.
#
#   SIGFACTORY=<checkout> SHOP=<booted copy of the shop> ruby verification/stored_callers/shapes.rb APP
require "fileutils"
require "open3"

FILES = {
  "app/models/people.rb" => <<~RUBY,
    class People
      def initialize(import)
        @import = import
      end

      def finish = @import.title

      def again = self.class.new(nil)

      def self.none = new(nil)
    end
  RUBY
  "app/models/no_people.rb" => <<~RUBY,
    class NoPeople < People
      def initialize = super(nil)

      def finish = "none"
    end
  RUBY
  "app/models/late_people.rb" => <<~RUBY,
    class LatePeople < People
      def initialize(import = nil)
        super
      end
    end
  RUBY
  "app/models/two_people.rb" => <<~RUBY
    class TwoPeople
      KINDS = { "a" => People, "b" => LatePeople }.freeze
      def direct = People.new(nil)
      def union(flag) = (flag ? People : LatePeople).new(nil)
      def table(name) = KINDS.fetch(name).new(nil)
      def sent = People.public_send(:new, nil)
      def handed = [nil].map(&People.method(:new))
      def called = People.method(:new).call(nil)
      def made = Class.new(People).new(nil)
      def splat = People.new(*[nil])
      def maybe(name) = People.new(Order.find_by(note: name))
      def in_a_block = itself.then { People.new(nil) }
    end
  RUBY
}.freeze
INTERFACE = <<~RBS
  interface _Needs_title
    def title: (?) -> untyped
  end
  class People
    def initialize: (_Needs_title import) -> void
  end
RBS

app = File.expand_path(ARGV.fetch(0))
tree = ENV.fetch("SIGFACTORY")
tool = { "BUNDLE_GEMFILE" => "#{tree}/Gemfile", "SIGFACTORY_CHECKER" => ENV.fetch("SIGFACTORY_CHECKER", "scarp") }
run = ->(*args) { Open3.capture2e(tool, "bundle", "exec", "ruby", "-I#{tree}/lib", "#{tree}/exe/sigfactory", *args, chdir: app).first }
FileUtils.rm_rf(app)
FileUtils.cp_r("#{ENV.fetch("SHOP")}/.", app, preserve: true)
FILES.each { |path, text| File.write(File.join(app, path), text) }
File.write(File.join(app, "config/sigfactory.rb"), "\nSigfactory.infer_types = true\n", mode: "a")
written = run.("rbs")
abort written unless written.include?("rounds")
before = run.("check", "--no-baseline").lines
File.write(File.join(app, "sig/interface_parameters.rbs"), INTERFACE)
(run.("check", "--no-baseline").lines - before).grep(/\Aapp/).each do |line|
  path, number = line.split(":")
  puts "#{File.readlines(File.join(app, path))[number.to_i - 1].strip}\n    #{line.split(" ", 2).last}"
end
