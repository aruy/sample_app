// Entry point for the build script in your package.json
import "@hotwired/turbo-rails"
import "./controllers"

import "bootstrap/dist/css/bootstrap.min.css"
import "bootstrap"

import "./styles/main.css"
import "./styles/users.css"

import { library, dom } from "@fortawesome/fontawesome-svg-core"
import { fas } from "@fortawesome/free-solid-svg-icons"
import { far } from "@fortawesome/free-regular-svg-icons"
import { fab } from "@fortawesome/free-brands-svg-icons"

library.add(fas , far , fab)
dom.watch();
