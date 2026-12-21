# frozen_string_literal: true

require_relative "test_helper"

class LookupPremiseTest < Minitest::Test
  Tool = Sigfactory::Redefined

  def definition(**changes)
    Tool::Definition.new(**{ path: "app/box.rb", offset: 1, line: 2, owners: ["Box"], singleton: false,
                           names: ["weight"], label: "def", settled: true, def: true }.merge(changes))
  end

  def test_both_open_paths_must_be_accounted_for
    send = definition(def: false, owners: nil, names: nil, settled: false, label: "public_send of a computed name")
    prepend = send.with(label: "prepend of Feature")
    rows = [definition, send, prepend]
    assert_equal 1, Tool.reasons_for(rows).size
    assert_equal 1, Tool.reasons_for(rows - [send]).size
    assert_empty Tool.reasons_for(rows, lookup: true)
    assert_equal 1, Tool.reasons_for(rows).size
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, "SIGFACTORY_LOOKUP_PREMISE"
  end

  def test_a_known_dimension_or_a_different_source_of_replacement_still_blocks
    unknown = definition(def: false, owners: nil, names: nil, settled: false, label: "prepend of Feature")
    [unknown.with(names: ["weight"]), unknown.with(owners: ["Box"]), unknown.with(label: "eval"),
     definition(offset: 2, line: 3)].each do |replacement|
      assert Tool.reasons_for([definition, replacement], lookup: true).key?(["app/box.rb", 2])
    end
  end
end
