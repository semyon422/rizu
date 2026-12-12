// Native <dialog> replacement for SweetAlert: showAppDialog({title, text|html, confirmText, showCancel, danger})
// resolves true when the confirm button is clicked, false on cancel/Esc/backdrop.
var appDialog = null
var appDialogResolve = null

function getAppDialog() {
	if (appDialog) {
		return appDialog
	}

	var dialog = document.createElement("dialog")
	dialog.className = "app-dialog"
	dialog.setAttribute("aria-labelledby", "app-dialog-title")
	dialog.innerHTML = "<h2 id=\"app-dialog-title\" class=\"app-dialog__title\"></h2>"
		+ "<div class=\"app-dialog__body\"></div>"
		+ "<div class=\"app-dialog__actions\">"
		+ "<button type=\"button\" class=\"app-dialog__cancel\">Cancel</button>"
		+ "<button type=\"button\" class=\"app-dialog__confirm\">OK</button>"
		+ "</div>"
	document.body.appendChild(dialog)

	dialog.querySelector(".app-dialog__confirm").addEventListener("click", function () {
		dialog.close("confirm")
	})
	dialog.querySelector(".app-dialog__cancel").addEventListener("click", function () {
		dialog.close("cancel")
	})
	dialog.addEventListener("click", function (event) {
		if (event.target === dialog) {
			dialog.close("cancel")
		}
	})
	dialog.addEventListener("close", function () {
		if (appDialogResolve) {
			var resolve = appDialogResolve
			appDialogResolve = null
			resolve(dialog.returnValue === "confirm")
		}
	})

	appDialog = dialog
	return dialog
}

function showAppDialog(options) {
	var dialog = getAppDialog()

	if (dialog.open) {
		dialog.close("cancel")
	}

	dialog.querySelector(".app-dialog__title").textContent = options.title || ""
	var body = dialog.querySelector(".app-dialog__body")
	if (options.html !== undefined) {
		body.innerHTML = options.html
	} else {
		body.textContent = options.text || ""
	}

	var confirmButton = dialog.querySelector(".app-dialog__confirm")
	confirmButton.textContent = options.confirmText || "OK"
	confirmButton.className = "app-dialog__confirm" + (options.danger ? " app-dialog__confirm--danger" : "")
	dialog.querySelector(".app-dialog__cancel").style.display = options.showCancel ? "" : "none"

	dialog.returnValue = ""
	dialog.showModal()
	confirmButton.focus()

	return new Promise(function (resolve) {
		appDialogResolve = resolve
	})
}

// reCAPTCHA callback (data-callback="onSubmit" on the auth pages' buttons):
// submits the form containing the button that triggered it.
function onSubmit(token) {
	var button = document.querySelector(".g-recaptcha")
	if (button && button.form) {
		button.form.submit()
	}
}

// The stored preference may be "system"; the data-theme attribute is always
// resolved to a concrete "light"/"dark" so CSS needs no system variants.
function resolveTheme(theme) {
	if (theme === "system" && window.matchMedia) {
		return window.matchMedia('(prefers-color-scheme: dark)').matches ? "dark" : "light"
	}
	return theme
}

function main() {
	let theme = localStorage.getItem("theme")

	if (!theme) {
		theme = resolveTheme("system")

		localStorage.setItem("theme", theme)
	}

	const html = document.querySelector("html")
	html.setAttribute("data-theme", resolveTheme(theme))

	if (window.matchMedia) {
		window.matchMedia('(prefers-color-scheme: dark)').addEventListener("change", () => {
			if (localStorage.getItem("theme") === "system") {
				html.setAttribute("data-theme", resolveTheme("system"))
			}
		})
	}

	document.addEventListener("htmx:responseError", (event) => {
		showAppDialog({
			title: "Server Error",
			html: "<div align='left'>" + event.detail.xhr.responseText + "</div>",
			confirmText: "Reload page",
			danger: true,
		}).then((confirmed) => {
			if (confirmed) {
				window.location.reload();
			}
		})
	})
}

main()
