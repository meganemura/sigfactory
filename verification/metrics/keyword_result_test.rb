# frozen_string_literal: true

require_relative "keyword_result"
require_relative "../lean/selector_replay"

def link(source)
  parsed = Prism.parse(source)
  raise unless parsed.success?

  KeywordResult.link(parsed.value.statements.body.first, :run)
end

source = <<~RUBY
  class Packet
    def run = pass(title: "abc")
    private
    def pass(h) = read(h)
    def read(x) = x[:title]
  end
RUBY
raise unless link(source).take(3) == %i[title pass read]

{ ":title" => ":other", "read(h)" => "missing(h)", "x[:title]" => "x.fetch(:title)",
  "read(h)\n" => "read(h) if h\n", "private" => "include Other",
  'title: "abc"' => 'title: "abc", title: "def"', "pass(h)" => "pass(h, **kw)",
  "x[:title]\n" => "x[:title]\n  def read(x) = nil\n" }.each do |from, to|
  raise from if link(source.sub(from, to))
end
SelectorReplay.verify([<<~LEAN])
  import KeywordResult
  open Sigfactory.KeywordResult Sigfactory.KeywordTransfer
  #guard result id [0] (some 1) [.replace none]
  #guard !keeps id [0] (some 1) [.replace none]
  #guard !result id [1] (some 1) [.replace none]
  #guard result id [0,1] (some 1) [.away]
LEAN
puts "One link, eight refusals and four result controls passed"
