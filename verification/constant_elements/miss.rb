# Rows whose real class the written type does not name.
OKS = { "TrueClass" => /bool|true/, "FalseClass" => /bool|false/, "DateTime" => /::DateTime|::Date\b/, "nil" => /nil|\?\z|void/, "ActiveSupport::SafeBuffer" => /SafeBuffer|::String/ }
form = nil
File.foreach(ARGV[0], chomp: true) do |l|
  form = l if l.start_with?("==")
  m = l.match(/\A   (z\w+)\s+(\S.*?)\s{2,}(.*)\z/) or next
  next if m[3].start_with?("untyped", "raised") || m[2].start_with?("raised")
  top = m[3].dup; nil while top.gsub!(/\[[^\[\]]*\]/, "")
  real = m[2][/\A[\w:]+/]
  puts "#{form} #{l.squeeze(" ")}" unless top.match?(OKS[real] || /::#{real}(?![\w:])/)
end
