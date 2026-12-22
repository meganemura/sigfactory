# frozen_string_literal: true

CASES = ["nil", "false", '"visible"'].product([" ", "\n"]).map do |rhs, sep|
  src = <<~SRC
    class Q
      def get
        @x ||= #{rhs}; end;#{sep}  def reset; @x = 1; end
    end
  SRC
  ["#{rhs} #{sep == " " ? 'same' : 'separate'}", src, "Q.new.get", "Q#get"]
end
