# frozen_string_literal: true

require_relative "behavioral_diff"

module VerifiedChanges
  # Syntax eligibility only. A compatible input contract is a separate
  # obligation and a single snapshot supplies no evidence of a change.
  class BehavioralInventory
    def self.scan(root, partial: false)
      counts = Hash.new(0)
      isolated = Hash.new(0)
      Dir.glob("{app,lib}/**/*.rb", base: root).sort.each do |path|
        counts[:files] += 1
        text = File.read(File.join(root, path))
        tree = Prism.parse(text)
        raise "parse failure" unless tree.success?
        tree.value.breadth_first_search do |node|
          if node.is_a?(Prism::DefNode)
            isolated[:definitions] += 1
            begin
              # A syntax probe, not a claim about actual owner or dispatch.
              probe = BehavioralDiff.new("class Probe\n#{node.slice}\nend")
              probe.method_expr(node.name)
              isolated[:eligible] += 1
              isolated[:"arity_#{probe.arity(node.name)}"] += 1
            rescue BehavioralDiff::Unknown => e
              isolated[e.message.split(":").first] += 1
            end
          end
          false
        end
        begin
          source = BehavioralDiff.new(text, partial: partial)
        rescue BehavioralDiff::Unknown
          counts[:unsupported_files] += 1
          next
        end
        source.methods_by_name.each_key do |name|
          counts[:methods_in_scope] += 1
          begin
            source.method_expr(name)
            counts[:eligible] += 1
            counts[:empty_bodies] += 1 unless source.methods_by_name.fetch(name).body
          rescue BehavioralDiff::Unknown => e
            counts[e.message.start_with?("unsupported expression:") ? e.message : e.message.split(":").first] += 1
          end
        end
      end
      { app: File.basename(root), eligible: counts.delete(:eligible) || 0, counts: counts, isolated: isolated }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  partial = !!ARGV.delete("--partial")
  abort "Usage: ruby behavioral_inventory.rb [--partial] APP ..." if ARGV.empty?
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::BehavioralInventory.scan(_1, partial: partial) })
end
