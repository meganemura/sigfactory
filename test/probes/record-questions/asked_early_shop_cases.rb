# frozen_string_literal: true

# A question that initialize asks ahead of super reads nil.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note.rb" => "class Note < ApplicationRecord\n  self.table_name = \"orders\"\n  attr_reader :early\n  \n  def initialize(...)\n    early = fresh\n    super\n    @early = [early]\n  end\n  def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\nend\n"
  },
  "insert" => []
}.freeze
CASES = [["asked before super in initialize", nil, "nil", "Note#fresh"]].freeze
