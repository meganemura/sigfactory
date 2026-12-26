# frozen_string_literal: true

# The last expression in each example is true only when Ruby breaks the
# particular promise on the indicated line. No application is loaded.
module Examples
  Example = Data.define(:name, :ruby, :signature, :line, :broken)

  # The class exists and is usable. Its ancestry is different from the one
  # that a caller reading the signature would rely on.
  CLASSES = {
    plain: "class Desk; end",
    subclass: "class Stand; end; class Desk < Stand; end",
    factory: "Desk = Class.new",
    struct: "Desk = Struct.new(:slot)",
    nested: "module Room; class Desk; end; end",
    qualified: "module Room; end; class Room::Desk; end",
    reopened: "class Desk; end; class Desk; def size = 1; end",
    delegated: "class Desk; def method_missing(*) = nil; end",
    extended: "module Shelf; end; class Desk; extend Shelf; end",
    included: "module Shelf; end; class Desk; include Shelf; end"
  }.freeze

  def self.relations
    CLASSES.flat_map do |name, body|
      owner = body.include?("Room") ? "Room::Desk" : "Desk"
      scope = owner == "Desk" ? "" : "module Room\nend\n"
      top = scope.count("\n")
      base = "module Rack; def label = 'a'; end; #{body}"
      mixin = "#{scope}module Rack\nend\nclass #{owner}\n"
      rows = %w[include prepend extend].map do |verb|
        target = verb == "extend" ? "#{owner}.singleton_class" : owner
        Example.new("#{name} #{verb}", base, "#{mixin}  #{verb} ::Rack\nend\n", top + 4, "!#{target}.ancestors.include?(Rack)")
      end
      rows << Example.new("#{name} parent", "class Rack; end; #{body}", "#{scope}class Rack\nend\nclass #{owner} < ::Rack\nend\n", top + 3, "!(#{owner} < Rack)")
      rows << Example.new("#{name} interface", body, "#{scope}interface _Label\n  def label: () -> String\nend\nclass #{owner}\n  include ::_Label\nend\n", top + 5, "!#{owner}.new.respond_to?(:label)")
      rows << Example.new("#{name} self", "class Rack; end; module Tag; end; #{body}; #{owner}.include(Tag)", "#{scope}class Rack\nend\nmodule Tag : ::Rack\nend\n", top + 3, "#{owner}.ancestors.include?(Tag) && !(#{owner} < Rack)")
      rows
    end
  end

  # Different ways to pass a non-string to a block. The method's own
  # result is unconstrained, so a row about the result cannot rescue it.
  VALUES = %w[1 nil false :red 1.5 true 0xff Object.new [] {}].freeze

  def self.blocks
    VALUES.flat_map do |value|
      {
        keyword: ["yield(label: #{value})", "label: String", "|label:| label"],
        optional: ["yield(**{label: #{value}})", "?label: String", "|label: nil| label"],
        keywords: ["yield(extra: #{value})", "**String", "|**opts| opts.fetch(:extra)"],
        rest: ["yield(*[#{value}])", "*String", "|*args| args.fetch(0)"]
      }.map do |name, (send, params, read)|
        ruby = "class Desk; def visit; #{send}; end; end"
        rbs = "class Desk\n  def visit: () { (#{params}) -> untyped } -> void\nend\n"
        Example.new("#{name} #{value}", ruby, rbs, 2, "!Desk.new.visit { #{read} }.is_a?(String)")
      end
    end
  end

  def self.all = relations + blocks
end
