# frozen_string_literal: true

# becomes copies what the record's own new_record? gives.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note.rb" => "class Note < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\nend\n",
    "app/models/odd.rb" => "class Odd < ApplicationRecord\n  self.table_name = \"orders\"\n  def new_record? = 7\nend\n"
  },
  "insert" => []
}.freeze
CASES = [["a new_record? of its own, then becomes", nil, "7", "Note#fresh"]].freeze
