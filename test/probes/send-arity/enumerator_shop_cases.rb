# frozen_string_literal: true

# An enumerator of a method that a value names hands on what its own `each`
# is given, so the text does not say how many arguments the method gets. Each
# form stands in a shop of its own, since it may reach any method of its class.
FORMS = {
  "to_enum" => "to_enum(way).each(odd) {}",
  "enum_for" => "enum_for(way).each(odd) {}",
  "to_enum, to_a" => "to_enum(way).to_a(odd)",
  "to_enum, each_entry" => "to_enum(way).each_entry(odd) {}",
  "to_enum on another object" => "itself.to_enum(way).each(odd) {}"
}.freeze
# Beside each class with a private method stands one with a public method.
SHOP = {
  "write" => FORMS.values.zip("a"..).flat_map do |body, name|
    { "row" => "private ", "open" => "" }.map do |kind, how|
      ["app/models/#{kind}_#{name}.rb", "class #{kind.capitalize}#{name.upcase}\n  def go = kept_#{kind}(1)\n  def poke(way, odd) = #{body}\n  #{how}def kept_#{kind}(item = 2) = @item = item\nend\n"]
    end
  end.to_h
}.freeze
CASES = FORMS.keys.zip("A"..).flat_map { |name, one| [[name, nil, "\"x\"", "Row#{one}#kept_row(item)"], ["#{name}, public", nil, "\"x\"", "Open#{one}#kept_open(item)"]] }.freeze
