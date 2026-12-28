// Hyperkit for Turbo, started with the Action Cable connection that
// turbo-rails keeps: `import "hyperkit/turbo-rails"`, after Turbo itself.
import {cable} from "@hotwired/turbo-rails"
import {start} from "hyperkit/turbo"

start({cable})
