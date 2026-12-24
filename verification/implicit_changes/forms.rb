# name => [asked def lines, code between, extra text]
W='@printed = true'
FORMS={
"control"=>["def to_s = clear.to_s",'"#{self}"',""],
"pure"=>["def to_s = 1.to_s",'"#{self}"',""],
"othervar_to_s"=>["def to_s\n    #{W}\n    \"x\"\n  end",'"#{self}"',""],
"othervar_explicit"=>["def mark\n    #{W}\n    \"x\"\n  end",'mark',""],
"othervar_puts"=>["def to_s\n    #{W}\n    \"x\"\n  end",'$stdout.sync.to_s + format("%s", self)',""],
"count_each"=>["include Enumerable\n  def each\n    @count = 0\n    yield 1\n    self\n  end",'map { |x| x }',""],
"for_each"=>["def each\n    @count = 0\n    yield 1\n    self\n  end","for x in self do x end",""],
"hash_key"=>["def hash\n    @hashed = 1\n    1\n  end",'{ self => 1 }',""],
"eq"=>["def ==(o)\n    @compared = o\n    true\n  end",'self != 1',""],
"elsewhere"=>["def label = 1.to_s",'"#{self}"',"class Printed\n  def to_s\n    @done = true\n    \"x\"\n  end\nend\n"],
"never_nil"=>["def to_s\n    @note = \"z\"\n    \"x\"\n  end",'"#{self}"',""],
"local_other"=>["def to_s\n    @note = nil\n    \"x\"\n  end",'"#{self.class.new}"',""],
"param_other"=>["def to_s\n    @note = nil\n    \"x\"\n  end",'one = self.class.new; "#{one}"',""],
"or_write"=>["def to_s\n    @text ||= \"x\"\n  end",'"#{self}"',""],
"inspect_msg"=>["def inspect\n    @note = nil\n    \"x\"\n  end",'"#{self}"',""],
}
TEXT=FORMS.map{|n,(d,c,x)| k=n.split("_").map(&:capitalize).join; "#{x}class #{k}\n  attr_reader :note\n  def set = @note = \"abc\"\n  def clear = @note = nil\n  #{d}\n  def go_#{n}\n    return \"\" unless note\n    #{c}\n    note.upcase\n  end\nend\n"}.join
if $0==__FILE__
 eval TEXT; FORMS.each_key{|n| o=Object.const_get(n.split("_").map(&:capitalize).join).new; o.set; r=(o.send("go_#{n}") rescue $!.class); puts "run #{n}: #{r.inspect}"}
end
