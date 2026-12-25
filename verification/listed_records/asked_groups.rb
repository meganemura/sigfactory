# frozen_string_literal: true

# The forms of merged_shop_cases.rb and asked_shop_cases.rb, one shop a form: Zask#ab is the call with the value that breaks it, held where no type is known.
dir = File.dirname(ENV.fetch("FORMS"))
model = File.read("#{APP}/app/models/coupon.rb")
list = ->(file) {
  text = File.read("#{dir}/#{file}_shop_cases.rb")
  box = Module.new
  box.module_eval(text[/\A.*?^\}(?:\.freeze)?\n(?=MADE)/m])
  box.const_get(:WORDS)
}
groups = []
%w[merged asked].each do |file|
  words = list.(file)
  plain, alone = words.partition { |_, (_, files, _, _)| files.empty? }
  shop = ->(name, rows) {
    files = rows.map { _1[1][1] }.reduce({}, :merge)
    appended = files.delete("append")
    files["vendor/tracking/records.rb"] = "#{File.read("#{APP}/vendor/tracking/records.rb")}#{appended}" if appended
    defs = rows.map { |word, (_, _, body, _)| "  def self.zz#{word}(attrs)\n    #{body}\n  end\n" }.join
    files["app/models/coupon.rb"] = model.sub(/^  # A class-level switch/) { "#{defs}\n#{$&}" }
    files["app/models/zask.rb"] = "class Zask\n#{rows.map { |word, (_, _, _, value)| "  def #{word}\n    $zz = #{value == "right" ? "{ code: \"a\" }" : value}\n    Coupon.zz#{word}($zz)\n  end\n" }.join}end\n"
    ["#{file} #{name}", files, "Zask"]
  }
  if file == "merged"
    alone = alone.select { |word, _| %w[md nb nc ne na mp mg].include?(word) }
  else
    apart = %w[dk ak ao ap aq ar as at au av aw ax dc de df dg dh dl dt du]
    together, alone = alone.partition { |word, _| !apart.include?(word) }
    named = together.map { |word, (name, files, body, value)|
      [word, [name, files.to_h { |path, text| [path.sub("zz.rb", "zz_#{word}.rb"), text.gsub(/\bcode\b/, "zcode_#{word}").gsub("Zcode", "Zcode#{word.capitalize}").gsub("ZCODES", "ZCODES_#{word.upcase}")] }, body.gsub(/\bcode\b/, "zcode_#{word}"), value]] }
    groups << shop.("named apart", named)
    groups.last[1]["app/models/coupon.rb"].sub!(/^  # A class-level switch/) { named.map { |word, _| "  def zcode_#{word} = 1\n" }.join + "\n#{$&}" }
  end
  alone.each { |word, row| groups << shop.("#{word} #{row[0]}", [[word, row], ["mz", words["mz"]]]) }
  closing = %w[be]
  plain = plain.reject { |word, _| closing.include?(word) || word == "mz" }.map { |word, row| [word, row] }
  plain.each_slice(14).with_index { |rows, i| rows += [["mz", words["mz"]]]
    groups << shop.("plain #{i}", rows) }
end
groups
