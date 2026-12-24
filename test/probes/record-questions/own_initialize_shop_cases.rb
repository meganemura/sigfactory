# frozen_string_literal: true

# A model whose initialize leaves out super keeps nil in each variable.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note.rb" => "class Note < ApplicationRecord\n  self.table_name = \"orders\"\n  def initialize(*)\n    @one = 1\n  end\n  def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\nend\n"
  },
  "insert" => []
}.freeze
CASES = [["an initialize without super", nil, "nil", "Note#fresh"]].freeze
