# frozen_string_literal: true

# Writes pages with the installed Jbuilder and notes what each block got:
# the builder, an element of a list, or a pair of a Hash.
#
# Boundary: JbuilderTemplate gets a context that renders nothing, since no
# call here renders a partial. It touches no file.

require_relative "../../../conformance"

Contracts::Conformance.run("builder_blocks", on: :archives, dependencies_of: %w[jbuilder actionpack]) do |check|
  require "active_support/all"
  require "action_dispatch"
  require "action_view"
  require "jbuilder"
  require "jbuilder/jbuilder_template"

  # What a block got, told from the builder and the list of the call. A
  # builder answers every name, so it is compared by Ruby's own equal?.
  same = BasicObject.instance_method(:equal?)
  kind = lambda do |given, builder, list|
    if same.bind_call(given, builder) then "builder"
    elsif Array === given then "pair"
    elsif list.include?(given) then "element"
    else given.nil? ? "nil" : "other"
    end
  end
  seen = nil
  check.observing do
    seen = { "Jbuilder" => -> { Jbuilder.new }, "JbuilderTemplate" => -> { JbuilderTemplate.new(Object.new) } }.to_h do |name, build|
      list = %w[tea rice]
      lazy = Enumerator.new { |out| list.each { out << _1 } }
      calls = {
        "key" => ->(json, &block) { json.lines(&block) },
        "key of a list" => ->(json, &block) { json.lines(list, &block) },
        "key of an enumerator" => ->(json, &block) { json.lines(lazy, &block) },
        "key of a Hash" => ->(json, &block) { json.lines({ tea: 1 }, &block) },
        "key of nil" => ->(json, &block) { json.lines(nil, &block) },
        "set!" => ->(json, &block) { json.set!(:lines, &block) },
        "set! of a list" => ->(json, &block) { json.set!(:lines, list, &block) },
        "array!" => ->(json, &block) { json.array!(list, &block) },
        "array! of nothing" => ->(json, &block) { json.array!(&block) },
        "call" => ->(json, &block) { json.(list, &block) }
      }
      [name, calls.transform_values do |call|
        json = build.call
        got = []
        call.call(json) { |given| got << kind.call(given, json, list) }
        got
      end]
    end
  end
  check.saw(blocks: seen)
end
