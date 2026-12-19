import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["input", "toggle"]

  toggle() {
    const input = this.inputTarget
    const button = this.toggleTarget
    const show = input.type === "password"

    input.type = show ? "text" : "password"
    button.setAttribute("aria-label", show ? "Hide password" : "Show password")
    button.setAttribute("aria-pressed", String(show))

    const showIcon = button.querySelector(".password-toggle-icon--show")
    const hideIcon = button.querySelector(".password-toggle-icon--hide")
    if (showIcon && hideIcon) {
      if (show) {
        showIcon.setAttribute("hidden", "")
        hideIcon.removeAttribute("hidden")
      } else {
        showIcon.removeAttribute("hidden")
        hideIcon.setAttribute("hidden", "")
      }
    }
  }
}