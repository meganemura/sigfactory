SHOP = { "write" => {"app/models/k0a.rb" => "class K0a\n  def one = held_k0a(1)\n\n  private\n\n  def held_k0a(item) = @kept = item\nend\n", "app/models/ch21.rb" => "class Ch21\n  def one = held_h21(1)\n  def two(name = \"h21\") = send(\"held_\" + name, :odd)\n  attr_reader :kept\n\n  private\n\n  def held_h21(item) = @kept = item\nend\n"} }.freeze
RUN = "Ch21.new.tap { |b| b.two }.kept"
CASES = [["h21_part_plus", nil, ":odd", "Ch21#held_h21(item)"], ["h21_part_plus plain", nil, "1", "K0a#held_k0a(item)"]].freeze
