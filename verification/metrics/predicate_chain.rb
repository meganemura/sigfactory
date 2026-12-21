# frozen_string_literal: true

require_relative "../lean/selector_replay"

lines = [<<~LEAN]
  import PredicateChain
  open Sigfactory.PredicateChain Sigfactory.SuperResult Sigfactory.CallerDecision
  def bodies : Nat → Body
    | 0 => .fallback 0
    | 1 => .terminal 1
    | 2 => .delegate
    | _ => .terminal 2
  def original : List Lookup.Slot := [.body 0, .body 1]
  #guard decision bodies (fun _ => .nil_) (compact bodies [.body 2, .blocked, .body 1]) == none
LEAN
counts = Hash.new(0)
values = {nil => ".nil_", false => ".false_", 0 => "(.other 0)", "" => "(.string 0)"}
%i[include prepend].product(%i[empty delegate terminal effect], values.keys, [true, false]).each do |op, kind, value, flag|
  parent = Class.new { define_method(:flag) { flag } }
  child = Class.new(parent) do
    def flag = @override || super
  end
  layer = Module.new
  case kind
  when :delegate
    layer.module_eval { def flag = super }
  when :terminal
    layer.define_method(:flag) { !flag }
  when :effect
    layer.module_eval do
      def flag
        @visited = true
        super
      end
    end
  end
  row = child.new
  row.instance_variable_set(:@override, value)
  before = row.flag
  child.public_send(op, layer)
  after = row.flag
  if kind == :effect
    raise unless before == after
    counts[row.instance_variable_defined?(:@visited) ? :effect_observed : :effect_skipped] += 1
    next
  end
  ids = {child => ".body 0", parent => ".body 1", layer => {empty: ".miss", delegate: ".body 2", terminal: ".body 3"}.fetch(kind)}
  slots = child.ancestors.take(3).map { |owner| ids.fetch(owner) }
  yes = "(.other 1)"
  no = ".false_"
  env = "(fun i => if i == 0 then #{values.fetch(value)} else if i == 1 then #{flag ? yes : no} else #{flag ? no : yes})"
  chain = "[#{slots.join(", ")}]"
  lines << "#guard decision bodies #{env} original == some #{before ? true : false}"
  lines << "#guard decision bodies #{env} #{chain} == some #{after ? true : false}"
  lines << "#guard decide (compact bodies #{chain} = compact bodies original) == #{kind != :terminal}"
  if kind != :terminal
    raise unless before.equal?(after)
    counts[:compact] += 1
  else
    counts[(before ? true : false) == (after ? true : false) ? :same_branch : :changed_branch] += 1
  end
end
SelectorReplay.verify(lines)
puts counts
