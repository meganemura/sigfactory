# frozen_string_literal: true

# ruby write_merged.rb DIR NAME+NAME ... puts forms of different rules into
# one shop, since a shop takes most of a minute. A HOLE there is conclusive.
# An untyped is not: a form of another rule in the shop may be why, so such
# a form is run alone (write_cases.rb) where its answer matters. The forms
# of a text open or extend one object, which holds the other rules, so they
# are never merged.
require_relative "forms"
dir, *shops = ARGV
shops.each do |shop|
  write = {}
  cases = shop.split("+").map do |name|
    form = FORMS.fetch(name)
    letter = name[0]
    named = ->(text) { text.gsub(/\b(Swap|Shopper|LoudNote|Mover)\b/) { "#{_1}#{letter.upcase}" } }
    form[:write].each do |path, text|
      path = path.sub(%r{(swap|shopper|loud_note|mover)\.rb\z}) { "#{$1}_#{letter}.rb" }
      raise "#{path} twice in #{shop}" if write.key?(path) && write[path] != named.(text)
      write[path] = named.(text)
    end
    [name, nil, "7", form[:target]]
  end
  File.write(File.join(dir, "#{shop}_shop_cases.rb"), "# frozen_string_literal: true\nSHOP = #{{ "config" => "Sigfactory.infer_types = true\n", "write" => write }.inspect}.freeze\nCASES = #{cases.inspect}.freeze\n")
end
