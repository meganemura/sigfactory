$:.unshift File.join(ENV.fetch("CHECKOUT"), "lib")
require "sigfactory/request_writes"
names = Sigfactory::RequestWrites::READS.to_a
args = { :[] => [:good], fetch: [:good], dig: [:good], require: [:good], permit: [{ good: [:x] }], expect: [{ good: [:x] }], expect!: [{ good: [:x] }], key?: [:id], has_key?: [:id], include?: [:id], member?: [:id], value?: ["1"], has_value?: ["1"], values_at: [:id, :good], slice: [:id, :good], except: [:page], without: [:page], merge: [{ z: 1 }], reverse_merge: [{ z: 1 }], with_defaults: [{ z: 1 }], each_with_object: [[]], :== => [1], :!= => [1], eql?: [1], is_a?: [Hash], kind_of?: [Hash] }
make = { "Parameters" => -> { ActionController::Parameters.new("id" => "1", "good" => { "x" => "2" }, "page" => "3") }, "path hash" => -> { { id: "1", good: { x: "2" }, page: "3" } }, "HWIA" => -> { { id: "1", good: { x: "2" }, page: "3" }.with_indifferent_access } }
make.each do |kind, build|
  names.each do |name|
    [false, true].each do |block|
      whole = build.call
      result = begin
        block ? whole.public_send(name, *args[name].to_a) { |*x| x.first } : whole.public_send(name, *args[name].to_a)
      rescue StandardError
        next
      end
      puts "#{kind}##{name} gives itself (block #{block})" if result.equal?(whole)
      begin
        if result.respond_to?(:[]=) && !result.is_a?(String) && !result.is_a?(Array)
          result[:id] = 9
        elsif result.respond_to?(:replace) then result.clear
        end
      rescue StandardError
      end
      puts "#{kind}##{name} changes the key (block #{block})" unless whole[:id] == "1"
    end
  end
end
puts "done #{names.size}"
