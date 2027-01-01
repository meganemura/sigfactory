# frozen_string_literal: true

# A super row can have no argument information, even for an explicit list.
def self.row(name, signatures, expression)
  files = {
    "probe.rb" => <<~RUBY,
      require_relative 'parent'
      class Sub < Parent
        def pick(x)
          list = ["s"]
          #{expression}
        end
      end
      class Q
        def get = Sub.new.pick(1)
      end
    RUBY
    "parent.rb" => "class Parent\n  def pick(l, *rest) = l.first\nend\n",
    "sig/parent.rbs" => "class Parent\n  def pick: #{signatures}\nend\n"
  }
  [name, files, "Q.new.get", "Q#get"]
end

CASES = [
  row("elements", "(Array[Integer]) -> Integer | (Array[String]) -> String", "super(list)"),
  row("literal list", "(Array[Integer]) -> Integer | (Array[String]) -> String", "super(['bag'])"),
  row("literal list reversed", "(Array[String]) -> String | (Array[Integer]) -> Integer", "super(['bag'])"),
  row("same answer", "(Array[String]) -> String | (Array[Symbol]) -> String", "super(list)"),
  row("different arity", "(Array[Integer], Integer) -> Integer | (Array[String]) -> String", "super(list)"),
  row("one signature", "(Array[String]) -> String", "super(list)")
].freeze
