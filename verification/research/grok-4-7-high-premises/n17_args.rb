# frozen_string_literal: true

# Stand-in of MarkdownRenderer#initialize at Writebook 45422f2.

class MarkdownRenderer
  attr_reader :seen

  def initialize(*args)
    @seen = args
  end
end

opts = { filter_html: false }
r = MarkdownRenderer.new(opts)
puts "args=#{r.seen.inspect} class=#{r.seen.class} first=#{r.seen.first.class}"
