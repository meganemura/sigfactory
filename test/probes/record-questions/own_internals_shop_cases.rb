# frozen_string_literal: true

# An init_internals of the model leaves the variables out.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note.rb" => "class Note < ApplicationRecord\n  self.table_name = \"orders\"\n  private def init_internals\n    @one = 1\n  end\n  def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\nend\n"
  },
  "insert" => []
}.freeze
CASES = [["an init_internals of its own", nil, "nil", "Note#gone"]].freeze
