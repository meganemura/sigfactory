CASES = [
  "x[0], _y = extra, 1", "for x[0] in [extra] do end", "begin; raise extra; rescue => x[0]; end",
  "x[0] &&= extra", "x[0] /= 2.0", "(x)[0], _y = extra, 1", "(x)[0] &&= extra", "x[0] ||= extra", "nil",
  "x[:z] ||= extra"
].map do |s|
  start, read = s.include?(":z") ? ["[1].tally", "x[:z]"] : ["[1, 2]", "x.first"]
  [s, "class Box\n  def read(extra)\n    x = #{start}\n    #{s}\n    #{read}\n  end\nend\n", 'Box.new.read("s")', 'Box#read']
end
CASES.each { |s,c,e,_| eval(c); p [s,eval(e)] } if __FILE__ == $0
