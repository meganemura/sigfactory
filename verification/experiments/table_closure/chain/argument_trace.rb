# frozen_string_literal: true

require "json"

module Chain
  # Capture the checker's whole refusal, not just the first line printed.
  # Run only on the fixed product in disposable environments. No overrides
  # to what the checker returns, and no execution values.
  class ArgumentTrace
    attr_reader :rows

    def initialize
      @rows = Hash.new { |h,k| h[k] = [] }
    end

    def record(product,method,calls,answer,options)
      answer = answer.to_h
      names = answer.select { |_,(_,why)| why.to_s.match?(/value passed at \S+ is untyped/) }.keys
      return if names.empty?
      details = [calls,options.fetch(:loose,[])].map do |list|
        list.map do |site|
          call = product.fresh(product.folded(method.parameters,site))
          matched = call.spread ? nil : product.match(method.parameters,call)
          [site.path,site.line,site.name,site.kind,site.receiver_type,site.reached,
           site.arguments,site.keywords,site.spread,matched]
        end
      end
      names.each do |name|
        id = "p:#{method.owner}##{method.name}(#{name})"
        row = [answer.fetch(name).last,method.parameters.map { |p| [p.kind,p.name] },
               options.fetch(:defaults,{}).fetch([method.owner,method.name,name],nil),*details]
        rows[id] << row unless rows[id].last == row
      end
    end

    def hook
      trace = self
      Module.new do
        define_method(:types) do |method,calls,**opts|
          answer = super(method,calls,**opts)
          trace.record(self,method,calls,answer,opts)
          answer
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  require "sigfactory"
  trace = Chain::ArgumentTrace.new
  Sigfactory::Parameters.singleton_class.prepend(trace.hook)
  code = Sigfactory::CLI.new.run(["rbs"])
  File.write(ARGV.fetch(0),JSON.generate(trace.rows))
  exit code
end
