# frozen_string_literal: true

# Which ways of writing a constant does Module#const_added see? A hook that
# sees every new entry of a constant table, whoever makes it, can watch at
# run time what the texts cannot show: that no library writes the name.
# It needs Ruby 3.2 or later and no checkout:
#
#   ruby PATH/const_added.rb
SEEN = []
module Watch
  def const_added(name)
    SEEN << [self, name] if %i[KEPT Kept].include?(name)
    super
  end
end
Module.prepend(Watch)
require "forwardable"
class Hole; end
ways = {
  "assignment in the body" => -> { Hole.class_eval("KEPT = 1") },
  "path assignment" => -> { eval("Hole::KEPT = 2") },
  "const_set" => -> { Hole.const_set(:KEPT, 3) },
  "send(:const_set)" => -> { Hole.send(:const_set, :KEPT, 4) },
  "or-assignment after removal" => -> { Hole.send(:remove_const, :KEPT); eval("Hole::KEPT ||= 5") },
  "multiple assignment" => -> { eval("Hole::KEPT, x = 6, 7") },
  "rescue target" => -> { eval("begin; raise 'x'; rescue => Hole::KEPT; end") },
  "for target" => -> { eval("for Hole::KEPT in [8]; end") },
  "class keyword" => -> { Hole.send(:remove_const, :KEPT); eval("class Hole::KEPT; end") },
  "module keyword" => -> { Hole.send(:remove_const, :KEPT); eval("module Hole::KEPT; end") },
  "Struct.new with a name" => -> { Struct.new("Kept", :a) },
  "autoload" => -> { Hole.send(:remove_const, :KEPT); Hole.autoload(:KEPT, "/nonexistent/kept.rb") },
  "string handed to def_delegator" => -> { Hole.send(:remove_const, :KEPT); Class.new { extend Forwardable; def_delegator "Hole.const_set(:KEPT, :late)", :to_s, :boom }.new.boom },
  "trace_var string" => -> { trace_var(:$vx, "Hole.const_set(:KEPT, :later)"); $vx = 1 },
  "Class#dup copies the table" => -> { Object.const_set(:Copy, Hole.dup); },
}
ways.each do |label, way|
  before = SEEN.size
  begin way.call; rescue Exception => e; note = " (#{e.class})"; end
  puts "#{SEEN.size > before ? "seen  " : "UNSEEN"} #{label}#{note}"
end
p copy_holds: Copy.const_defined?(:KEPT, false), copy_value: (Copy.const_get(:KEPT, false) rescue $!.class)
