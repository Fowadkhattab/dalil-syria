const { app, BrowserWindow, shell } = require('electron');
function createWindow(){
 const win = new BrowserWindow({width:1200,height:820,minWidth:360,minHeight:600,autoHideMenuBar:true,backgroundColor:'#f6f8f5',webPreferences:{contextIsolation:true,nodeIntegration:false}});
 win.loadURL('https://dalil-syria.pages.dev/');
 win.webContents.setWindowOpenHandler(({url})=>{ if(url.startsWith('https://')||url.startsWith('mailto:')||url.startsWith('tel:')) shell.openExternal(url); return {action:'deny'}; });
}
app.whenReady().then(()=>{createWindow();app.on('activate',()=>{if(BrowserWindow.getAllWindows().length===0)createWindow();});});
app.on('window-all-closed',()=>{if(process.platform!=='darwin')app.quit();});
