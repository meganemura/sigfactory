# frozen_string_literal: true
# rbs_inline: enabled

require_relative "data_shapes/shape"
require_relative "data_shapes/yaml_text"
require_relative "data_shapes/json_schema"
require_relative "data_shapes/strong_json_text"

module Sigfactory
  # Types for the data of a YAML file, from a schema that a person wrote. It
  # is a library inside sigfactory: it names nothing else of Sigfactory and
  # touches no file, so it can move to a gem of its own
  # (test/data_shapes_test.rb loads it alone).
  #
  # The schema only claims. A type comes out where the file's own data was
  # held to every part of that type, so a schema that is wrong, or that was
  # read wrongly here, costs a type and never gives a false one.
  # docs/data-shapes.md says what that shows and what it does not.
  module DataShapes
    # The comment by which editors find the schema of a YAML file
    # (yaml-language-server), so a project need not name it a second time.
    MODELINE = /^\s*#\s*yaml-language-server\s*:\s*\$schema\s*=\s*(\S+)/ #: Regexp

    # What a file and a shape give: the RBS type of the loaded value, or nil
    # with the reasons. A reason names places and classes and never a value,
    # since a configuration file may hold a secret.
    Judged = Data.define(
      :type, #: String?
      :reasons #: Array[String]
    )

    #: (String, Shape::t, ?symbolize_names: bool) -> Judged
    def self.judge(text, shape, symbolize_names: false)
      value = YamlText.read(text, symbolize_names:)
      misses = shape.misses(value, "$")
      return Judged.new(type: nil, reasons: misses) if misses.any?

      Judged.new(type: shape.seen([value]).rbs, reasons: [])
    rescue YamlText::Unread => e
      Judged.new(type: nil, reasons: [e.message])
    end

    # The path or URL of the schema that the text names for itself.
    #: (String) -> String?
    def self.schema_named(text) = text[MODELINE, 1]
  end
end
