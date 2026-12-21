# frozen_string_literal: true

require_relative "../lean/selector_replay"

module LookupPair
  module_function

  # The ID belongs to a definition across both snapshots, even when
  # redefined in the same owner. Bodies return their ID for the oracle.
  def observe(receiver, registry)
    method = receiver.method(:sample)
    raise unless registry.fetch(method.owner) == method.call

    receiver.class.ancestors.take_while { |owner| owner != Object }.map do |owner|
      registry[owner]
    end
  end

  def term(slots)
    values = slots.map do |slot|
      case slot
      when nil then "some .miss"
      when :hole then "none"
      when :blocked then "some .blocked"
      else "some (.body #{Integer(slot)})"
      end
    end
    "[#{values.join(', ')}]"
  end

  def check
    base = Class.new { def sample = 1 }
    parent = Class.new(base) { def sample = 2 }
    child = Class.new(parent)
    object = child.new
    ids = { base => 1, parent => 2 }
    before = observe(object, ids)
    lines = ["import LookupPair", "open Sigfactory PartialLookup"]
    emit = lambda do |path, expected|
      lines << "#guard ReceiverTransfer.reuse (winner #{term(before)}) (winner #{term(path)}) == #{expected}"
    end
    edit = lambda do |owner, id|
      owner.define_method(:sample) { id }
      ids[owner] = id
      emit.call(observe(object, ids), object.sample == 2)
    end
    edit.call(base, 3)
    mod = Module.new
    child.include(mod)
    emit.call(observe(object, ids), true)
    edit.call(mod, 4)
    edit.call(child, 5)
    child.remove_method(:sample)
    ids.delete(child)
    mod.remove_method(:sample)
    ids.delete(mod)
    emit.call(observe(object, ids), true)
    edit.call(parent, 6)
    emit.call([:hole, 2], false)
    emit.call([:blocked, 2], false)
    emit.call([nil, 2, :hole], true)
    emit.call([2], true)
    # The selected body can stay fixed while its super changes.
    root = Class.new { def sample = 1 }
    wrapper = Class.new(root) { def sample = super + 1 }
    instance = wrapper.new
    original = instance.method(:sample)
    result = instance.sample
    root.define_method(:sample) { 3 }
    raise unless original == instance.method(:sample) && result == 2 && instance.sample == 4

    lines << "#guard ReceiverTransfer.reuse (winner #{term([7, 1])}) (winner #{term([7, 3])})"
    lines << "#guard !ReceiverTransfer.reuse (winner #{term([1])}) (winner #{term([3])})"
    SelectorReplay.verify(lines)
    puts "6 Ruby snapshots and 4 path controls plus super boundary passed"
  end
end

LookupPair.check if $PROGRAM_NAME == __FILE__
