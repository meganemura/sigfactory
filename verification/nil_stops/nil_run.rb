# frozen_string_literal: true

# Jobs where nil reaches a use that shows it: SEEN beside "cleared" is a hole of NilStops of CHECKOUT.
#
#   CHECKOUT=<sigfactory> bundle exec ruby nil_run.rb
$LOAD_PATH.unshift "#{ENV.fetch("CHECKOUT")}/lib"
require "sigfactory"
require "sigfactory/nil_stops"
require "tmpdir"
ON_NIL = NilClass.instance_methods.map(&:to_s) + NilClass.private_instance_methods.map(&:to_s)
SEEN = "#{Dir.tmpdir}/nil_seen"
$seen = []
module Kernel
  def see(x) = $seen << x.inspect
end
job = ->(body) { "class Job\n#{body}\nend\n" }
one = "  def perform(u) = one(u)\n"
{
  "control" => job["  def perform(u)\n    u.pack\n    see(u)\n  end"],
  "ensure" => job["  def perform(u)\n    u.pack\n  ensure\n    see(u)\n  end"],
  "a block before" => job["  def perform(u)\n    [].each { u.pack }\n    see(u)\n  end"],
  "an argument before the call" => job["  def perform(u) = u.pack(see(u))"],
  "in the first statement's own part" => job["  def perform(u)\n    u.pack || see(u)\n  end"],
  "retry" => job["  def perform(u)\n    n = 0\n    begin\n      see(u) if n > 0\n      n += 1\n      u.pack\n    rescue NoMethodError\n      retry if n < 2\n    end\n  end"],
  "a loop's next turn" => job["  def perform(u)\n    2.times do |i|\n      next see(u) if i == 1\n      begin\n        u.pack\n      rescue StandardError\n        1\n      end\n    end\n  end"],
  "one def in two classes, extended" => job["#{one}  def one(u) = u.pack"] + "module Mix\n  def one(u) = see(u)\nend\nRUN = Job.new.extend(Mix)\n",
  "prepended by another text" => job["#{one}  def one(u) = u.pack"] + "module Mix\n  def one(u) = see(u)\nend\nJob.prepend(Mix)\n",
  "a class made below" => job["#{one}  def one(u) = u.pack"] + "RUN = Class.new(Job) { def one(u) = see(u) }.new\n",
  "a class made below with a module" => job["#{one}  def one(u) = u.pack"] + "module Mix\n  def one(u) = see(u)\nend\nRUN = Class.new(Job) { include Mix }.new\n",
  "a singleton class's include" => job["#{one}  def one(u) = u.pack"] + "module Mix\n  def one(u) = see(u)\nend\nRUN = Job.new.tap { |j| j.singleton_class.include(Mix) }\n",
  "undef and method_missing" => job["#{one}  def one(u) = u.pack\n  def method_missing(name, *a) = see(a.first)\n  def respond_to_missing?(*) = true"] + "Job.send(:undef_method, :one)\n",
  "remove_method, a module below" => "module Mix\n  def one(u) = see(u)\nend\n" + job["  include Mix\n#{one}  def one(u) = u.pack"] + "Job.remove_method(:one)\n",
  "yield" => job["  def perform(u)\n    go { u.pack }\n    see(u)\n  end\n  def go = 1"],
  "a lambda" => job["  def perform(u)\n    l = -> { u.pack }\n    see(u)\n    l\n  end"],
  "arguments of the def as a list" => job["  def perform(u)\n    u.pack\n  rescue NoMethodError => e\n    see(e.receiver)\n  end"],
  "a flip in a while" => job["  def perform(u)\n    i = 0\n    while (i += 1) < 3\n      see(u) if i == 2\n      (u.pack rescue 1)\n    end\n  end"],
  "case with a pattern" => job["  def perform(u)\n    case u\n    in nil then see(u)\n    else u.pack\n    end\n  end"],
  "a string of code" => job["  def perform(u)\n    see(eval(\"u\"))\n    u.pack\n  end"],
  "ruby2 keywords" => job["  def perform(u) = one(a: u)\n  def one(h) = see(h[:a])"],
  "a numbered rest" => job["  def perform(u) = one(1, u)\n  def one(n, *) = two(*)\n  def two(u) = see(u)"],
  "forwarded all" => job["  def perform(u) = one(u)\n  def one(...) = two(...)\n  def two(u) = see(u)"],
  "nameless rest and a zsuper" => "class Up\n  def one(*a) = see(a.first)\nend\n" + job["#{one}  def one(*) = super"].sub("class Job", "class Job < Up"),
  "a nameless rest read by a block's binding" => job["  def perform(u) = one(u)\n  def one(*) = [1].each { two(*) }\n  def two(u) = see(u)"],
  "alias of the def" => job["#{one}  def one(u) = u.pack\n  alias two one\n  def one(u) = see(u)"],
  "safe call in a call's args" => job["  def perform(u)\n    nil&.go(u.pack)\n    see(u)\n  end"],
  "an op write" => job["  def perform(u)\n    @a ||= u.pack\n    see(u)\n  end"].sub("  def perform", "  def initialize = @a = 1\n  def perform"),
  "an attribute's op write" => job["  attr_accessor :a\n  def perform(u)\n    self.a = 1\n    self.a ||= u.pack\n    see(u)\n  end"],
  "a throw" => job["  def perform(u)\n    catch(:x) { throw(:x); u.pack }\n    see(u)\n  end"],
  "a condition that is a flip-flop" => job["  def perform(u)\n    if (1 == 2)..(u.pack)\n      1\n    end\n    see(u)\n  end"],
  "a call that does not run its argument" => job["  def perform(u)\n    defined?(go(u.pack))\n    see(u)\n  end"],
  "a string's part" => job["  def perform(u) = one(\"\#{u}\")\n  def one(u) = see(u)"],
  "a refinement of nil" => "module Ref\n  refine(NilClass) { def pack = 1 }\nend\nusing Ref\n" + job["  def perform(u)\n    u.pack\n    see(u)\n  end"],
  "nil's own def in a test" => job["  def perform(u)\n    u.pack\n    see(u)\n  end"] + "x = nil\ndef x.pack = 1\n",
  "pack from a module in Object" => job["  def perform(u)\n    u.pack\n    see(u)\n  end"] + "module Every\n  def pack = 1\nend\nObject.include(Every)\n"
}.each do |name, text|
  $seen.clear
  read = { "a.rb" => text }
  definitions = Sigfactory::Redefined.definitions(read)
  # The names that a definition may give nil count as ones that nil answers, as NilCalls has it.
  loose = definitions.select { |d| d.owners.nil? || d.owners.intersect?(%w[NilClass Object Kernel BasicObject Every]) }.flat_map { _1.names || [] }.map(&:to_s)
  raises = ->(n) { !ON_NIL.include?(n) && !loose.include?(n) }
  related = { "::Job" => name.include?("a module below") ? ["::Mix"] : [], "::Mix" => [], "::Up" => ["::Job"] }
  stops = Sigfactory::NilStops.new(read, definitions, related, above: ->(_) { false }, hides: raises, **(Sigfactory::NilStops.instance_method(:initialize).parameters.include?([:keyreq, :from]) ? { from: Set.new } : {}), &raises).stops?("::Job", "perform", "u")
  pid = fork do
    eval(text, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
    begin
      (Object.const_defined?(:RUN) ? RUN : Job.new).perform(nil)
    rescue StandardError
      nil
    end
    File.write(SEEN, $seen.join(","))
  end
  Process.wait(pid)
  saw = File.exist?(SEEN) ? File.read(SEEN) : "NOT RUN"
  File.delete(SEEN) if File.exist?(SEEN)
  puts "#{(stops ? (saw.include?("nil") ? "HOLE" : "cleared") : "untyped").ljust(8)} saw #{saw.ljust(8)} #{name}"
end
