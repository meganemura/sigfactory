# frozen_string_literal: true

# A macro whose parameter gets another value before its first statement: the
# default of another parameter runs first, and may write the parameter, set
# it by its name, or change the string it holds.
WAYS = {
  "a write in a default" => ["name, extra = (name = :size)", ":other"],
  "a write in a keyword's default" => ["name, extra: (name = :size)", ":other"],
  "a write in a lambda in a default" => ["name, extra = -> { name = :size }.call", ":other"],
  "a multiple assignment in a default" => ["name, extra = ((name, _) = :size, 1)", ":other"],
  "a named group in a default" => ["name, extra = (/(?<name>size)/ =~ 'size')", ":other"],
  "binding in a default" => ["name, extra = binding.local_variable_set(:name, :size)", ":other"],
  "eval in a default" => ["name, extra = eval('name = :size')", ":other"],
  "a string changed in a default" => ["name, extra = name.replace('size')", "+'other'"],
  "a literal string changed in a default" => ["name, extra = name.replace('size')", "'other'"],
  "a string changed by a call in a default" => ["name, extra = turn(name)", "'other'"],
  "another name of binding in a default" => ["name, extra = frame, more = extra.local_variable_set(:name, :size)", ":other"],
  "a block in a default" => ["name, extra = plain { name = :size }", ":other"],
  "a call that passes nothing in a default" => ["name, extra: plain", ":other"],
  "another name of binding that no code reads" => ["name, extra = frame", ":other"],
  "code before a constant path in a default" => ["name, extra = (name = :size; Object)::String", ":other"],
  "a string changed before a constant path in a default" => ["name, extra = (turn(name); Object)::String", "'other'"],
  "the frame before a constant path in a default" => ["name, extra = (binding.local_variable_set(:name, :size); Object)::String", ":other"],
  "no default used" => ["name, extra = (name = :size)", ":other, nil"],
  "a default of nil" => ["name, extra = nil", ":other"],
  "defaults that are literals" => ["name, extra = 'x', *rest, some: [1, :a], **more", ":other"]
}.freeze

BODIES = {
  "a string" => "class_eval(\"def \#{name} = 'x'\")",
  "define_method" => "define_method(name) { 'x' }",
  "a send" => "send(:define_method, name) { 'x' }",
  "a heredoc" => "class_eval <<~MADE\n  def \#{name}\n    'x'\n  end\nMADE"
}.freeze

CASES = BODIES.flat_map do |form, body|
  WAYS.map do |way, (parameters, arguments)|
    source = <<~RUBY
      class Pic
        def size = 1

        class << self
          alias frame binding
        end

        def self.plain = block_given? ? yield : 1

        def self.turn(text) = text.replace("size")

        def self.mk(#{parameters})
      #{body.gsub(/^/, "    ")}
        end

        mk(#{arguments})
      end
    RUBY
    ["#{form}, #{way}", source, "Pic.new.size", "Pic#size"]
  end
end
