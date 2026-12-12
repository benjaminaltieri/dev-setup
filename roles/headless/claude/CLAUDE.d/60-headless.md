## Headless agent box
This machine runs headless and is reached remotely (SSH / Rex) from a Mac. The `machine-context`
skill's "Headless operation" section has the details; load it before touching networking, power,
SSH or display settings. Anything that must run on the Mac (e.g. an SSH tunnel) has to be
labelled "on the Mac, in a local terminal". There is no clipboard and no local browser window.
