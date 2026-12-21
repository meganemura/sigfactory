# frozen_string_literal: true

require "tmpdir"
require "fileutils"

# A process-local replay for ordinary, stable Ruby lookup. Review the
# baseline before changes. Never reconstruct a pin after an invalidation.
module SendLookupReplay
  extend self

  def snapshot(obj, name, pin)
    current = obj.public_method(name)
    return "[some (.body 2)]" unless current == pin && current.original_name == name
    "[some (.body 1)]"
  rescue NameError
    "[some .blocked]"
  end

  def run
    lines = ["import SendLookup", "open Sigfactory Sigfactory.PrimitiveSend Sigfactory.SendLookup"]
    cases = 0
    compare = lambda do |rows, expected|
      list = "[#{rows.join(', ')}]"
      lines << "#guard keep (List.map (classify 1) #{list}) (.direct 0 []) ⟨1,0,false,0⟩ .hash == #{expected}"
      cases += 1
    end
    %i[send public_send __send__].each do |name|
      base = Class.new { def target(x) = x }
      obj = base.new
      pin = obj.public_method(name)
      raise unless pin.owner == (name == :__send__ ? BasicObject : Kernel) && pin.source_location.nil?
      original = snapshot(obj, name, pin)
      compare.call([original], false)
      begin
        pin.call(:target)
        raise "primitive accepted too few arguments"
      rescue ArgumentError
        # Ordinary binding rejected the call.
      end
      wrapper = Module.new { define_method(name) { |selector| super(selector, :extra) } }
      base.prepend(wrapper)
      raise unless obj.public_method(name).call(:target) == :extra
      compare.call([snapshot(obj, name, pin)], true)
      other = Class.new { def target(x) = x }.new
      saved = other.public_method(name)
      other.define_singleton_method(name) { |selector| super(selector, :extra) }
      raise unless other.public_method(name).call(:target) == :extra
      compare.call([original, snapshot(other, name, saved)], true)
    end
    missing = Class.new.new
    saved = missing.public_method(:send)
    missing.singleton_class.undef_method(:send)
    compare.call([snapshot(missing, :send, saved)], true)
    compare.call(["[none, some (.body 1)]"], true)
    compare.call(["[some .miss, some (.body 1), none]"], false)
    compare.call([], true)
    Dir.mktmpdir do |dir|
      %w[Positionals NewBinding PrimitiveSend SendLookup].each { |n| FileUtils.cp(File.join(__dir__, "#{n}.lean"), dir) }
      %w[Lookup PartialLookup].each { |n| FileUtils.cp(File.join(__dir__, "../experiments/method_ast/#{n}.lean"), dir) }
      file = File.join(dir, "Compare.lean")
      File.write(file, lines.join("\n"))
      runner = File.expand_path("../../bin/lean-run", __dir__)
      raise unless system({ "SIGFACTORY_LEAN_CACHE" => dir }, runner, "--check", file)
    end
    puts "#{cases} lookup decisions passed"
  end
end

SendLookupReplay.run if $PROGRAM_NAME == __FILE__
