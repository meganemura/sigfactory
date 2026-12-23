# Synthetic character-indexed columns. Not a measurement of checker output.
require "sigfactory/interfaces"
require "prism"

["a", "あ", "🍎", "e\u0301"].each do |char|
  counts = Hash.new(0)
  (0..32).each do |n|
    { true => "leaf(self); (leaf(nil) rescue :ok)",
      false => "(leaf(self) rescue :ok); leaf(nil)" }.each do |guarded, calls|
      text = %Q{  def read = ("#{char * n}"; #{calls})}
      col = text.index("nil")
      expected = [[1], guarded]
      raw = Sigfactory::Interfaces.around(text, 1, col)
      fixed = Sigfactory::Interfaces.around(text, 1, text[0, col].bytesize)
      raise [char, n, expected, fixed].inspect unless fixed == expected
      counts[if raw == expected
               :correct
             elsif raw.first.empty?
               :unmapped
             elsif guarded
               :missed_guard
             else
               :spurious_guard
             end] += 1
    end
  end
  p [char, counts]
end
