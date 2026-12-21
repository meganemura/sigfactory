# frozen_string_literal: true

require_relative "direct_reader"

module VerifiedChanges
  class ReaderPaths
    def self.scan(root)
      graph = ReceiverOrigins.new
      graph.declarations(root)
      graph.index(root)
      counts = Hash.new(0)
      columns = []
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |file|
        begin
          source = DirectReader.new(File.read(File.join(root, file)), partial: true)
        rescue BehavioralDiff::Unknown
          counts[:unsupported_files] += 1
          next
        end
        source.methods_by_name.each_key do |name|
          begin
            steps, field, explicit = source.path(name)
          rescue BehavioralDiff::Unknown => e
            counts[e.message] += 1
            next
          end
          origin = graph.origins(source.owner.to_s, false, field)
          unless origin == [:column]
            counts[origin.empty? ? "unresolved" : origin.join("+")] += 1
            next
          end
          col = graph.column(source.owner.to_s, field)
          unless DirectReader::SUPPORTED.include?(col.fetch(:kind))
            counts[:unsupported_type] += 1
            next
          end
          route = steps.size > 1 ? :forwarded : (explicit ? :explicit : :implicit)
          counts[route] += 1
          columns << col
        end
      end
      { app: File.basename(root), counts: counts, kinds: columns.map { _1[:kind] }.tally }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::ReaderPaths.scan(_1) })
end
