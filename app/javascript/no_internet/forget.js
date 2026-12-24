// On the first page after signing out (NoInternetHelper#no_internet_forget_tag): the copies this computer was prepared
// with go away, players' names too. A tournament being run here stays: it is nowhere else.
const { Store } = await import(document.querySelector("script[data-no-internet-store]").dataset.noInternetStore)
if (Store.used()) await (await Store.open()).forget()
