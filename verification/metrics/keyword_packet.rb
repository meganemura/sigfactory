# frozen_string_literal: true

require "rbs"
require_relative "../lean/selector_replay"

module KeywordPacket
  class Parent
    def read(y:, x:) = [y, x]
  end

  class Child < Parent
    attr_accessor :replacement

    def read(x:, y:)
      x = replacement unless replacement == :skip
      super
    end
  end

  IDS = { x: 1, y: 2, z: 3 }.freeze
  TYPES = { "::String" => "⟨.str, []⟩", "bool" => "⟨.bool, []⟩", "bool?" => "⟨.bool, [.nil]⟩" }.freeze
  VALUES = { nil => 0, true => 1, false => 2, "text" => 3 }.freeze

  # Only the required-keyword fragment of the fixture signatures.
  def self.contract(source)
    signature = RBS::Parser.parse_method_type(source)
    f = signature.type
    return if signature.block || !signature.type_params.empty?
    return unless f.is_a?(RBS::Types::Function) && f.required_positionals.empty? &&
      f.optional_positionals.empty? && !f.rest_positionals && f.trailing_positionals.empty? &&
      f.optional_keywords.empty? && !f.rest_keywords

    entries = f.required_keywords.map do |name, param|
      id = IDS[name]
      ty = TYPES[param.type.to_s]
      return unless id && ty
      [id, ty]
    end
    clauses = entries.map { |id, ty| "| #{id} => #{ty}" }.join(" ")
    [entries.map(&:first), "(fun k => match k with #{clauses} | _ => ⟨.nil, []⟩)"]
  end

  def self.check
    obj = Child.new
    lines = ["import KeywordPacket", "open KeywordPacket Constructor Defaults",
             "def kind : Nat → Tag | 0 => .nil | 3 => .str | _ => .bool",
             "def initial : Nat → Nat | 1 => 1 | _ => 3"]
    ["(x: String)", "(x: untyped)", "(?x: bool)", "(bool, x: bool)", "(**bool)"].each do |sig|
      raise if contract("#{sig} -> void")
    end
    [:skip, *VALUES.keys].each_with_index do |write, i|
      obj.replacement = write
      writes = write == :skip ? [] : [VALUES.fetch(write)]
      lines << "def v#{i} := current initial (fun k => if k == 1 then #{writes.inspect} else [])"
      [{ x: true, y: "text" }, { y: "text", x: true }].each do |args|
        result = obj.read(**args).map { VALUES.fetch(_1) }
        lines << "#guard run [⟨params [2,1], .finish⟩] (packet [1,2] v#{i}) == .returned #{result.inspect}"
      end
      ["bool?", "bool"].each do |type|
        accepted = write != "text" && (type == "bool?" || !write.nil?)
        names, tags = contract("(y: ::String, x: #{type}) -> void")
        lines << "#guard KeywordPacket.check [1,2] #{names.inspect} kind #{tags} v#{i} == #{accepted}"
      end
    end
    ["(x: bool)", "(x: bool, y: ::String, z: bool)"].each do |sig|
      names, tags = contract("#{sig} -> void")
      lines << "#guard !KeywordPacket.check [1,2] #{names.inspect} kind #{tags} v0"
    end
    SelectorReplay.verify(lines)
    puts "10 Ruby comparisons, 12 contract checks and 5 unsupported controls passed"
  end
end

KeywordPacket.check if $PROGRAM_NAME == __FILE__
