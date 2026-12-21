# frozen_string_literal: true

require "rbs"
require "json"
require_relative "../lean/selector_replay"

module CreateCompletionRBS
  extend self

  def nullable(type)
    optional = type.is_a?(RBS::Types::Optional)
    core = optional ? type.type : type
    raise "unsupported return" unless core.is_a?(RBS::Types::Literal) && core.literal.equal?(true)

    optional
  end

  def check(root)
    contracts = JSON.parse(File.read("#{root}/lib/sigfactory/contracts.json")).fetch("contracts")
    rows = contracts.flat_map { _1.fetch("typed") }.select { _1["name"] == "save!" && _1["owner"] == "%{model}" }
    raise "unexpected contract count" unless rows.one?
    expected = RBS::Parser.parse_method_type(rows.first.fetch("type")).type.return_type
    lines = ["import CreateCompletion", "open Sigfactory.CreateCompletion"]
    lines << "example : covers #{nullable(expected)} := (nullableExact _).mpr rfl"
    owners = []
    Dir.glob("#{root}/test/fixture/shop/sig/sigfactory/*.rbs").each do |path|
      next unless File.read(path).include?("def save!")
      RBS::Parser.parse_signature(File.read(path)).last.each do |decl|
        decl.members.grep(RBS::AST::Members::MethodDefinition).each do |m|
          next unless m.name == :save!
          raise "unexpected save! shape" unless m.kind == :instance && m.overloads.one? && !m.overloading
          result = m.overloads.first.method_type.type.return_type
          lines << "example : covers #{nullable(result)} := (nullableExact _).mpr rfl"
          owners << decl.name.to_s
        end
      end
    end
    raise "unexpected Shop owners #{owners.inspect}" unless owners.sort == %w[Comment Coupon Customer GiftCoupon Labelled::_Shared LineItem Order].map { "::#{_1}" }
    SelectorReplay.verify(lines)
    puts "#{owners.size} Shop save! return types and one contract checked"
  end
end

CreateCompletionRBS.check(File.expand_path("../..", __dir__)) if $PROGRAM_NAME == __FILE__
