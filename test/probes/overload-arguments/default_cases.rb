# A default assignment runs only when its argument is omitted.
CASES = [
  ["keyword omitted", <<~RUBY, "Q.new.get(false)", "Q#pack"],
    class Q
      def get(flag)
        flag ? pack(label: "s", other: 0) : pack(label: "s")
      end
      private
      def pack(label:, other: (label = 1)) = label
    end
  RUBY
  ["keyword supplied", <<~RUBY, "Q.new.get(true)", "Q#pack"],
    class Q
      def get(flag)
        flag ? pack(label: "s", other: 0) : pack(label: "s")
      end
      private
      def pack(label:, other: (label = 1)) = label
    end
  RUBY
  ["positional rebinding through copy and call", <<~RUBY, "Q.new.get", "Q#take"],
    class Q
      def get = pack("s", 0)
      private
      def pack(label, other = (label = 1))
        copy = label
        take(copy)
      end
      def take(value) = value || nil
    end
  RUBY
  ["keyword rebinding through ivar", <<~RUBY, "q = Q.new; q.get; q.read", "Q#read"],
    class Q
      def get = pack(label: "s", other: 0)
      def read = @value
      private
      def pack(label:, other: (label = 1))
        @value = label
      end
    end
  RUBY
  ["ordinary default preserves input", <<~RUBY, "Q.new.get", "Q#pack"],
    class Q
      def get = pack(label: 1)
      private
      def pack(label:, other: 1) = label
    end
  RUBY
].freeze
