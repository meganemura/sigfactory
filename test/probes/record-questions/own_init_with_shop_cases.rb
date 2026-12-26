# frozen_string_literal: true

# A record from YAML that names no new_record holds nil.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/note.rb" => "class Note < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def fresh = new_record?\n  def gone = destroyed?\n  def was = previously_persisted?\n  def shut = readonly?\nend\n",
    "app/models/reader.rb" => "class Reader\n  def read = YAML.unsafe_load(\"--- !ruby/object:Note\\nactive_record_yaml_version: 2\\nattributes: {}\\n\")\nend\n"
  },
  "insert" => []
}.freeze
CASES = [["an init_with that YAML from a text calls", nil, "nil", "Note#fresh"]].freeze
