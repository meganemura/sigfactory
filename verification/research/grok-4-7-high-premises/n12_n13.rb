# frozen_string_literal: true

puts "String#match -> #{"abc".match(/a/).class}"

provider = Class.new do
  def self.match(src) = src
end
puts "EmbedProvider-like match -> #{provider.match("src").inspect}"

puts "File.readable?(path) -> #{File.readable?("/tmp")}"
