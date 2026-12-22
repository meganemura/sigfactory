require "test_helper"
class WrappedAliases < Minitest::Test
  def test_changes
    Dir.mktmpdir do |dir|
      Shop.copy(dir,database: true)
      path="app/models/lists.rb"
      calls=[
        "Array(given).each { |n| given << 1 if given.size == 1; n.upcase }",
        "Array(given).drop(given.replace([1]).size - 1).each { |n| n.upcase }",
        "Array(given).select { break [1] }.each { |n| n.upcase }",
        "Array(given).filter { break [1] }.each { |n| n.upcase }",
        "Array(given).each { |n| binding.local_variable_set(:n, 1); n.upcase }",
        "Array(given).each { |n| given.clear; given.push(0, 1) if n == 'a'; n.upcase }",
        "Array(given).each { |n| 1.times { n = 1 }; n.upcase }"
      ]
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
