require 'tydy'
require 'json'
require 'stringio'
require 'fileutils'
rows=File.readlines('/cache/auto-refs').map{|l|JSON.parse(l)}.select{|r|r['lines'].any?{|v|v.dig('result','complete')}}
rows.each_with_index do |r,i|
 next unless i==ENV.fetch("INDEX","0").to_i
 path="/tmp/trial#{i}"
 FileUtils.cp_r('/tmp/checked',path)
 FileUtils.cp("/tmp/compiled/Steepfile",path+"/Steepfile")
 out=StringIO.new
 status=Tydy::CLI.new(out,$stderr).run(['rename',r['method'],"narrow_probe_#{i}",'--root',path,'--templates','/tmp/compiled','--compile','/ren/auto-compile','--write'])
 lines=out.string.lines.map{|l|JSON.parse(l)}
 File.write("/cache/paired#{i}.json",JSON.generate(lines))
 p lines.filter_map{|l|l.dig("blocker","reason")&.scan(/noted|typed|method|receiver|write|declaration|template|call|name|symbol|untyped|interface/)}.uniq; p lines.filter_map{|l|l.dig("difference","key").to_s.scan(/failed|stale|template|typed|method|call/)}.uniq
 p [i,status,lines.any?{|l|l.dig('result','verdict')=='written'},lines.any?{|l|l.dig('edit','kind')=='test double'},lines.flat_map(&:keys).uniq]
 if status==0
  raise unless lines.any?{|l|l.dig('result','verdict')=='written'}
  Dir.chdir(path){system('tar','cf',"/cache/verified#{i}.tar",'app','test','lib') or raise}
 end
end
