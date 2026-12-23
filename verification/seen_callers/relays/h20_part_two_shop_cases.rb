SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch20.rb" => "class Ch20\n  def one = held_h20(1)\n  def two(a = \"he\", b = \"h20\") = send(\"\#{a}ld_\#{b}\", :odd)\n  attr_reader :kept\n\n  private\n\n  def held_h20(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch20.new.tap { |b| b.two }.kept"
CASES = [["h20_part_two", nil, ":odd", "Ch20#held_h20(item)"], ["h20_part_two plain", nil, "1", "K0a#held_k0a(item)"]].freeze
