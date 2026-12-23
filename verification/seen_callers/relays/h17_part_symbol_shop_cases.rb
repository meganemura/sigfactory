SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch17.rb" => "class Ch17\n  def one = held_h17(1)\n  def two(name = \"h17\") = send(:\"held_\#{name}\", :odd)\n  attr_reader :kept\n\n  private\n\n  def held_h17(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch17.new.tap { |b| b.two }.kept"
CASES = [["h17_part_symbol", nil, ":odd", "Ch17#held_h17(item)"], ["h17_part_symbol plain", nil, "1", "K0a#held_k0a(item)"]].freeze
