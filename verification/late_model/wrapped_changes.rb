require "test_helper"
class WrappedValues < Minitest::Test
  def test_changes
    Dir.mktmpdir do |dir|
      Shop.copy(dir,database: true)
      path="app/models/lists.rb"
      calls=[
        "Array(given).map { 1 }.each { |n| n.upcase }",
        "Array(given).fill(1).each { |n| n.upcase }",
        "Array(given).replace([1]).each { |n| n.upcase }",
        "Array(given).map! { 1 }.each { |n| n.upcase }",
        "Array(given).each_index { |n| n.upcase }",
        "Array(given).each_with_index { |n,i| i.upcase }",
        "Array(given).length.times { |n| n.upcase }",
        "a = Array(given); a.replace([1]); a.each { |n| n.upcase }",
        "a = Array(given); a[0] = 1; a.each { |n| n.upcase }"
      ]
      calls = calls.take(7) if ENV["CHAIN_ONLY"]
      source="class Lists\n"+calls.each_with_index.map { |call,i| "  def run#{i}(given); #{call}; end\n" }.join+"end\n"
      Probe.write(dir,path,source)
      script = <<~SRC
        require "./config/environment"
        #{calls.size}.times do |i|
          begin
            Lists.new.public_send("run"+i.to_s,["a"])
            abort
          rescue NoMethodError => e
            raise unless e.receiver.is_a?(Integer) && e.name == :upcase
          end
        end
      SRC
      _,err,ok=Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby,"-e",script,chdir:dir) }
      assert ok.success?,err
      code,out,log=Shop.sigfactory(dir,"check","--no-baseline",path)
      p code; puts log.lines.first(4)
      puts out
      assert_equal (2..calls.size+1).to_a,out.lines.grep(/upcase/).map { _1.split(":")[1].to_i }.uniq.sort,log
    end
  end
end
