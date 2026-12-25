require "net/http"
File.readlines(ARGV[0], chomp: true).each do |l|
  name, _, text = l.split("\t", 3)
  text = text.undump
  Object.send(:remove_const, :Odd) if Object.const_defined?(:Odd)
  v = begin
    eval(text, TOPLEVEL_BINDING)
    o = Odd.new; (o.respond_to?(:odd) ? o.odd : o.ask).class
  rescue Exception => e
    "raised #{e.class} #{e.message[0, 60]}"
  end
  puts "REAL\t#{name}\t#{v}"
end
