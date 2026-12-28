require "/tmp/h3/cases.rb"
require "/tmp/h3/seed.rb" if File.exist?("/tmp/h3/seed.rb")
types = {}
Dir["sig/sigfactory/**/*.rbs"].each { |f| c = nil; File.readlines(f).each { |l| c = $1 if l =~ /^\s*class (?:::)?(H\d+)\b/; types[c] = $1 if c && l =~ /def go: (.*)/ } }
C.each_with_index { |c, i|
  r = nil
  ActiveRecord::Base.transaction { begin; v = Object.const_get("H#{i}").new.go; r = "#{v.class} #{v.inspect[0, 60].tr("\n"," ")}"; rescue => e; r = "!! #{e.class}"; end; raise ActiveRecord::Rollback }
  puts "#{types["H#{i}"].to_s.ljust(50)} | #{r.to_s.ljust(50)} | #{c}" }
