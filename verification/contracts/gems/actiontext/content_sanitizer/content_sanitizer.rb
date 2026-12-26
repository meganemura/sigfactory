# frozen_string_literal: true

# The contract of ActionText::ContentHelper.sanitizer: a safe list
# sanitizer of rails-html-sanitizer, of its HTML 4 or its HTML 5 classes.
# README.md beside this file says what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# type. It loads no gem; content_sanitizer_conformance.rb does.

require_relative "../../../contract"

module Contracts
  class ContentSanitizer < Contract
    about "ActionText::ContentHelper.sanitizer gives a safe list sanitizer, of the HTML 4 classes or of the HTML 5 ones."

    STATEMENT = "mattr_accessor(:sanitizer, default: Rails::HTML4::Sanitizer.safe_list_sanitizer.new)"
    CLASSES = %w[Rails::HTML4::SafeListSanitizer Rails::HTML5::SafeListSanitizer].freeze
    VENDORS = %w[Rails::HTML4::Sanitizer::VendorMethods#safe_list_sanitizer Rails::HTML5::Sanitizer::<<self#safe_list_sanitizer].freeze

    stands_on "actiontext", "app/helpers/action_text/content_helper.rb" => []
    stands_on "activesupport", "lib/active_support/core_ext/module/attribute_accessors.rb" => [
      "Module#mattr_accessor: mattr_reader(*syms, instance_reader: instance_reader, instance_accessor: instance_accessor, default: default, location: location, &blk)",
      "Module#mattr_reader: definition << \"def self.\#{sym}; @@\#{sym}; end\"",
      "Module#mattr_reader: class_variable_set(\"@@\#{sym}\", sym_default_value) unless sym_default_value.nil? && class_variable_defined?(\"@@\#{sym}\")"
    ]
    stands_on "rails-html-sanitizer", "lib/rails/html/sanitizer.rb" => [
      "Rails::HTML4::Sanitizer::VendorMethods#safe_list_sanitizer: Rails::HTML4::SafeListSanitizer",
      "Rails::HTML5::Sanitizer::<<self#safe_list_sanitizer: Rails::HTML5::SafeListSanitizer"
    ]
    at_run_time "@@sanitizer of ActionText::ContentHelper", guarded: "the booted app holds an object of one of the two classes there once Action View has loaded, which is when the engine writes it " \
      "(the content_sanitizer gate), and no text of the app writes the class variable. A call of `sanitizer=` in the app takes the type away"
    observed_by "content_sanitizer_conformance"

    # The object is the default until Action View loads, and then the one of
    # the vendor that the app's configuration names, so the type holds both.
    gives "ActionText::ContentHelper::<<self#sanitizer", "() -> (#{CLASSES.map { "::#{_1}" }.join(" | ")})",
      by: ["Module#mattr_accessor", "Module#mattr_reader", *VENDORS], defined_by: STATEMENT, shape: "()", writers: ["sanitizer="], expands: "content_sanitizer"

    # The class of the default, and of what each vendor gives.
    SEEN = { "classes" => ["Rails::HTML4::SafeListSanitizer", *CLASSES] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("classes")
      lean.decide "agrees", lean.list(seen.map { lean.string(_1) }), about: "The sanitizer was a safe list sanitizer at first and after the write of each vendor."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Desk\n  def sanitizer: () -> (#{CLASSES.map { "::#{_1}" }.join(" | ")})\nend\n" \
        "module Rails\n  module HTML4\n    class SafeListSanitizer\n    end\n  end\n  module HTML5\n    class SafeListSanitizer\n    end\n  end\nend\n")
      probe.accepts "desk.sanitizer.class.new", desk: "::Desk", as: "(#{CLASSES.map { "::#{_1}" }.join(" | ")})"
      probe.refuses "desk.sanitizer.class.new", desk: "::Desk", as: "::String"
    end
  end
end
