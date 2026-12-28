require "/tmp/h3/cases2.rb"; load "/tmp/h3/seed.rb"
types = Hash.new { |h, k| h[k] = {} }
Dir["sig/sigfactory/**/*.rbs"].each { |f| c = nil; File.readlines(f).each { |l| c = $1 if l =~ /^\s*(?:class|module) (?:::)?(J\d+)\b/; types[c][$1] = $2 if c && l =~ /def (go): (.*)/ } }
D.each { |s, x, i| r = nil
  ActiveRecord::Base.transaction { begin; v = eval(x); r = "#{v.class} #{v.inspect.to_s[0, 40].tr("\n"," ")}"; rescue => e; r = "!! #{e.class} #{e.message[0,50]}"; end; raise ActiveRecord::Rollback }
  t = types["J#{i}"]["go"].to_s.sub("() ?{ (?) -> untyped } -> ", ""); next if t == "untyped"
  puts "#{t.ljust(38)}|#{r.to_s[0,40].ljust(40)}|#{s.lines[1..-2].join.gsub(/\s+/, " ")[0,95]}" }
