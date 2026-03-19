require "time"

puts "CPU Hog Fixture"
puts "project=dev-monitor-cpu-hog"
puts "started=#{Time.now.utc.iso8601}"

loop do
  Math.sqrt(rand + 0.000001)
end
