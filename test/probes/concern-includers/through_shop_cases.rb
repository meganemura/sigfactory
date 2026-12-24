# frozen_string_literal: true

# A concern that includes a concern takes its class methods along, to a class
# that code makes while it runs. In the form of bin/probe.
FORMS = {
  "in no other class (right)" => ["", "1"],
  "by itself" => ["class LaterN\n  def go = Class.new(SheetN).include(TalkN).said\nend\n", '"x"'],
  "through another" => ["module WideN\n  extend ActiveSupport::Concern\n  include TalkN\nend\nclass LaterN\n  def go = Class.new(SheetN).include(WideN).said\nend\n", '"x"'],
  "through two" => ["module WideN\n  extend ActiveSupport::Concern\n  include TalkN\nend\nmodule WiderN\n  extend ActiveSupport::Concern\n  include WideN\nend\nclass LaterN\n  def go = Class.new(SheetN).include(WiderN).said\nend\n", '"x"'],
  "through one that the hook mixes in" => ["module WideN\n  extend ActiveSupport::Concern\n  included { include TalkN }\nend\nclass LaterN\n  def go = Class.new(SheetN).include(WideN).said\nend\n", '"x"']
}.freeze
SHOP = { "write" => FORMS.values.each_with_index.flat_map do |(code, _), index|
  at = ("A".ord + index).chr
  fill = ->(text) { text.gsub(/(?<=[a-z])N\b/, at).gsub(/\bone\b/, "one_#{at.downcase}") }
  own = { "talk" => "module TalkN\n  extend ActiveSupport::Concern\n\n  class_methods do\n    def one = \"x\"\n  end\nend\n", "sheet" => "class SheetN\n  def self.one = 1\n  def self.said = one\nend\n" }
  code.scan(/^(?:class|module) .*?^end\n/m).each { |part| own[part[/\w+N/].delete_suffix("N").downcase] = part }
  own.map { |name, text| ["app/models/#{name}_#{at.downcase}.rb".sub("_#{at.downcase}.rb", "#{at.downcase}.rb"), fill.(text).gsub(/\b(Talk|Sheet|Later|Wide|Wider)#{at}\b/) { "#{$1}#{at.downcase}" }] }
end.to_h }.freeze
CASES = FORMS.each_with_index.map { |(form, (_, value)), index| [form, nil, value, "Sheet#{("a".ord + index).chr}.said"] }.freeze
