# frozen_string_literal: true

require "open3"
require "tmpdir"
require_relative "../lean/selector_replay"

def steep(dir)
  out, err, status = Open3.capture3({ "BUNDLE_GEMFILE" => File.expand_path("../../Gemfile", __dir__) },
                                    "bundle", "exec", "steep", "check", "-j1", chdir: dir)
  [status.exitstatus, out + err]
end

Dir.mktmpdir do |dir|
  Dir.mkdir("#{dir}/sig")
  File.write("#{dir}/Steepfile", <<~STEEP)
    target :app do
      signature "sig"
      check "probe.rb"
    end
  STEEP
  File.write("#{dir}/sig/probe.rbs", <<~RBS)
    class Width
      def self.take: ({ extra: Integer }) -> void
      def self.wide: () -> { extra: Integer, label: Integer }
    end
  RBS
  source = <<~RUBY
    class Width
      def self.take(packet)
        p({ label: "old" }.merge(packet)[:label])
      end
      def self.wide = { extra: 1, label: 2 }
    end
  RUBY
  path = "#{dir}/probe.rb"
  File.write(path, source + "Width.take({ extra: 1, label: 2 })\nWidth.take(Width.wide)\n")
  exit_code, output = steep(dir)
  raise output unless exit_code == 1 && output.scan("Ruby::ArgumentTypeMismatch").size == 2

  File.write(path, source + <<~RUBY)
    Width.take({ extra: 1 })
    # @type var h: { extra: Integer }
    h = { extra: 1 }
    h[:label] = 2
    Width.take(h)
  RUBY
  exit_code, output = steep(dir)
  raise output unless exit_code.zero?

  stdout, err, status = Open3.capture3(RbConfig.ruby, path)
  raise err unless status.success? && stdout.lines.map(&:strip) == ['"old"', "2"]
end

SelectorReplay.verify([<<~LEAN])
  import RecordWidth
  open Sigfactory.RecordWidth
  #guard bound [some 1] .unlisted == none
  #guard bound [some 1] .absent == some [some 1]
  #guard bound [some 1] (.optional [2]) == some [some 1, some 2]
  #guard bound [some 1] (.required [2]) == some [some 2]
  #guard bound [some 1] (.required [0]) == some [some 0]
LEAN
puts "Two width rejections, one accepted mutation, two Ruby outputs and five Lean controls passed"
