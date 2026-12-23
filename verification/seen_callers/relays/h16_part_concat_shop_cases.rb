SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch16.rb" => "class Ch16\n  def one = held_h16(1)\n  def two(name = \"h16\") = send(\"held\" \"_\#{name}\", :odd)\n  attr_reader :kept\n\n  private\n\n  def held_h16(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch16.new.tap { |b| b.two }.kept"
CASES = [["h16_part_concat", nil, ":odd", "Ch16#held_h16(item)"], ["h16_part_concat plain", nil, "1", "K0a#held_k0a(item)"]].freeze
