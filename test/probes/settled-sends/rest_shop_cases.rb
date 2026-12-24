# frozen_string_literal: true

# A macro sends each name of its rest parameter. Every caller writes the
# names, so only the methods of those names take what the send passes on. A
# hash beside the names is no name, and a method that a second macro of the
# same name passes one more name to takes it too. The two arguments in front
# keep the sends of the shop's gems away, which pass fewer.
fill = ->(name, more, called = "fill") { "class #{name}\n#{more}  def self.kept = new.run\n  def run = #{called}(\"a\")\n\n  private\n\n  def #{called}(item) = item.to_s\nend\n" }
FILES = {
  "rest_priced" => "module RestPriced\n  extend ActiveSupport::Concern\n  class_methods do\n    def rest_priced(currency, digits, *fields, **options)\n      fields.each do |field|\n        define_method(options.fetch(:as, \"\#{field}_x\")) do |**all|\n          self.send(field, **all)\n        end\n      end\n    end\n  end\nend\n",
  "rest_plain" => fill.("RestPlain", "  include RestPriced\n  rest_priced :yen, 0, :size, as: :total\n  def size = 1\n"),
  "rest_named" => fill.("RestNamed", "  include RestPriced\n  rest_priced :yen, 0, :size, :pour\n  def size = 1\n", "pour"),
  "rest_hash" => fill.("RestHash", "  include RestPriced\n  rest_priced :yen, 0, :brew, as: :total\n", "brew")
}.freeze
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FILES.transform_keys { "app/models/#{_1}.rb" } }.freeze
CASES = [
  ["a method that no caller of the macro names", nil, "\"a\"", "RestPlain#fill(item)"],
  ["one that a caller names", nil, "(RestNamed.new.pour_x(k: 1); { k: 1 })", "RestNamed#pour(item)"],
  ["one that a caller names beside a hash", nil, "(RestHash.new.total(k: 1); { k: 1 })", "RestHash#brew(item)"]
].freeze
