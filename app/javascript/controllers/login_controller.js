import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["submit", "error", "password", "passwordToggle"]

  async submit(event) {
    event.preventDefault()
    this.errorTarget.hidden = true
    this.errorTarget.textContent = ""
    this.submitTarget.disabled = true

    const form = this.element
    const token = document.querySelector('meta[name="csrf-token"]')?.content

    try {
      const response = await fetch(form.action, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "Accept": "application/json",
          "Content-Type": "application/json",
          "X-CSRF-Token": token || ""
        },
        body: JSON.stringify({
          email: form.elements.email.value,
          password: form.elements.password.value,
          remember_me: Boolean(form.elements.remember_me?.checked)
        })
      })

      if (response.ok) {
        window.location.assign("/dashboard")
        return
      }

      const payload = await response.json().catch(() => ({}))
      this.showError(payload.error?.message || "Sign in could not be completed. Try again.")
    } catch (_error) {
      this.showError("Sign in could not be completed. Try again.")
    } finally {
      this.submitTarget.disabled = false
    }
  }

  togglePassword() {
    const input = this.passwordTarget
    const button = this.passwordToggleTarget
    const show = input.type === "password"

    input.type = show ? "text" : "password"
    button.setAttribute("aria-label", show ? "Hide password" : "Show password")
    button.setAttribute("aria-pressed", String(show))

    const showIcon = button.querySelector(".authentication-password-icon--show")
    const hideIcon = button.querySelector(".authentication-password-icon--hide")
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

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = false
  }
}
