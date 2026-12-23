# frozen_string_literal: true

# Calls in plain sight, by a literal name and with or without a send, that
# give a method another body after the boot. No send of a computed name and
# no string is near them. Each class says "t" until go has run.
FORMS = {
  "Singleton" => ["define_singleton_method(:title) { 1 }", 1],
  "SingletonSent" => ["send(:define_singleton_method, :title) { 1 }", 1],
  "Redefine" => ["self.class.redefine_method(:title) { 1 }", 1],
  "RedefineSent" => ["self.class.send(:redefine_method, :title) { 1 }", 1],
  "Attribute" => ["self.class.class_attribute(:title)", nil],
  "AttributeSent" => ["self.class.send(:class_attribute, :title)", nil],
  "Delegate" => ["self.class.delegate(:title, to: :helper)", 1],
  "DelegateSent" => ["self.class.send(:delegate, :title, to: :helper)", 1],
  "Try" => ["self.class.try(:attr_reader, :title)", nil],
  "Require" => ["require(Rails.root.join(\"lib/patches/late_require.rb\").to_s)", 1],
  "RequireSent" => ["Kernel.send(:require, Rails.root.join(\"lib/patches/late_require_sent.rb\").to_s)", 1],
  "Accessor" => ["self.class.attr_reader(:title)", nil]
}.freeze
PICK = ENV["ONLY"] ? FORMS.slice(*ENV["ONLY"].split(",")) : FORMS
PATCH = { "Require" => "late_require", "RequireSent" => "late_require_sent" }.freeze
SHOP = {
  "write" => PICK.to_h { |name, (go, _)|
    ["app/models/late_#{name.gsub(/(?<!^)([A-Z])/, '_\1').downcase}_note.rb",
     "class Late#{name}Note\n  def go = #{go}\n\n  def title = \"t\"\n\n  def helper = [1].each_slice(1).map { |one| Struct.new(:title).new(one[0]) }[0]\n\n  def label = title\nend\n"]
  }.merge(PATCH.slice(*PICK.keys).to_h { |name, file| ["lib/patches/#{file}.rb", "class Late#{name}Note\n  def title = 1\nend\n"] })
}.freeze
CASES = PICK.map { |name, (_, value)| [name, nil, value.inspect, "Late#{name}Note#label"] }.freeze
if ENV["RUN"]
  PICK.each_key do |name|
    note = Object.const_get("Late#{name}Note").new
    before = note.label
    note.go
    puts "#{name} #{before.inspect} -> #{note.label.inspect}"
  end
end
