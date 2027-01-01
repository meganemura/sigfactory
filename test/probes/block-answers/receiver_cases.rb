# frozen_string_literal: true

# The receiver is evaluated in the enclosing method, before the inner
# method can run. A return from the caller's block makes that value visible.
def self.row(name, first, params = "")
  source = <<~RUBY
    class Tag
      def label = 5
    end
    class Parcel
      def label = "box"
      def each#{params}
        #{first}
        yield self
      end
    end
    class Reader
      def read
        Parcel.new.each { |item| return item.label }
        nil
      end
    end
  RUBY
  [name, source, "Reader.new.read", "::Reader#read"]
end

CASES = [
  *%w[Box Tin].map do |owner|
    source = <<~RUBY
      class Box; def offer; yield self; end; end; class Tin; def offer; yield self; end; end
      class Tin
        def to_ary = [1, 2]
      end
      class Reader
        def read
          #{owner}.new.offer { |item, other| return item }
          nil
        end
      end
    RUBY
    ["conversion #{owner}", source, "Reader.new.read", "::Reader#read"]
  end,
  *%w[Box Tin].map do |owner|
    source = <<~RUBY
      class Box; def offer; yield self; end; end; class Tin; def offer; yield self; end; end
      class Reader
        def read
          #{owner}.new.offer { |item| return item }
          nil
        end
      end
    RUBY
    ["same line #{owner}", source, "Reader.new.read", "::Reader#read"]
  end,
  row("ordinary yield", "yield Tag.new"),
  row("receiver", "def (yield Tag.new).stamp; end"),
  row("endless definition", "def (yield(Tag.new)).stamp = 1"),
  row("inside a block", "1.times { def (yield Tag.new).stamp; end }"),
  row("receiver calls the named block", "def (out.call(Tag.new)).stamp; end", "(&out)"),
  row("unrelated inner body", "def (Tag.new).stamp; yield Tag.new; end"),
  row("plain receiver", "def (Tag.new).stamp = 1")
].freeze
