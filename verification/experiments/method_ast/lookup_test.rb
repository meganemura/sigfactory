# frozen_string_literal: true

require "minitest/autorun"
require "open3"
require "tmpdir"

class LookupTest < Minitest::Test
  # The fixture assigns an ID at each definition, including replacements.
  # The public reflection API alone cannot distinguish undef from absence.
  NAME = :lookup_sample

  def install(owner, id)
    owner.define_method(NAME) { id }
    @definitions[owner] = id
  end

  def observe(label, receiver, expected)
    chain = receiver.singleton_class.ancestors
    slots = chain.map do |owner|
      if @blocked.include?(owner)
        ".blocked"
      elsif owner.public_instance_methods(false).include?(NAME)
        ".body #{@definitions.fetch(owner)}"
      else
        ".miss"
      end
    end
    actual = if expected
               assert_equal expected, receiver.public_send(NAME), label
               assert_equal expected, @definitions.fetch(receiver.method(NAME).owner), label
               "some #{expected}"
             else
               error = assert_raises(NoMethodError) { receiver.public_send(NAME) }
               assert_equal NAME, error.name
               "none"
             end
    @examples << "-- #{label}"
    @examples << "example : resolve [#{slots.join(', ')}] = #{actual} := by decide"
    @examples << "example : accepts [#{slots.join(', ')}] #{chain.index(@mixin)} 1 = #{expected == 1} := by decide"
  end

  def test_dispatch
    @blocked = []
    @definitions = {}
    @examples = []
    parent = Class.new
    install(parent, 9)
    @mixin = Module.new
    install(@mixin, 1)
    klass = Class.new(parent).include(@mixin)
    receiver = klass.new
    observe("include", receiver, 1)
    install(parent, 8)
    observe("replace a later definition", receiver, 1)
    install(klass, 2)
    observe("class override", receiver, 2)
    install(klass, 3)
    observe("replace on the same owner", receiver, 3)
    klass.send(:remove_method, NAME)
    observe("remove restores inherited body", receiver, 1)
    klass.send(:undef_method, NAME)
    @blocked << klass
    observe("undef stops lookup", receiver, nil)
    install(klass, 4)
    @blocked.clear
    front = Module.new
    install(front, 5)
    klass.prepend(front)
    observe("prepend", receiver, 5)
    install(receiver.singleton_class, 6)
    observe("singleton override", receiver, 6)

    Dir.mktmpdir do |dir|
      path = File.join(dir, "Replay.lean")
      model = File.read(File.join(__dir__, "Lookup.lean"))
      File.write(path, [model, "open Lookup", *@examples].join("\n"))
      log, status = Open3.capture2e("lean", path)
      assert status.success?, log
      refute_includes log, "sorryAx"
    end
  end
end
