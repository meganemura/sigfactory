# frozen_string_literal: true

# previously_persisted? gives what a destroyed? of a class below gives.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note.rb" => "class Note < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\nend\n",
    "app/models/low.rb" => "class Low < Note\n  def destroyed? = 7\nend\n"
  },
  "insert" => []
}.freeze
CASES = [["a destroyed? of a class below", nil, "7", "Note#was"]].freeze
