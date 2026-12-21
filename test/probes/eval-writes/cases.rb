CASES = [
  ["pure macro", <<~'SRC', 'Box.new.v', 'Box#v'],
    class Box
      def initialize = @x = 1
      def v = @x
    end
    class Other
      def self.build(name)
        class_eval "def #{name} = 1"
      end
      build :title
    end
  SRC
  ["writing macro", <<~'SRC', 'b = Box.new; b.title; b.v', 'Box#v'],
    class Box
      def initialize = @x = 1
      def v = @x
      def self.build(name)
        class_eval "def #{name} = (@x = 's')"
      end
      build :title
    end
  SRC
].freeze
