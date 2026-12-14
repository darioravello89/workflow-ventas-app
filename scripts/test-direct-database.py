#!/usr/bin/env python3
"""Disposable loopback MariaDB. Never reads app credentials or production databases."""
import json,os,pathlib,re,socket,subprocess,tempfile,time,shutil,secrets
repo=pathlib.Path(__file__).resolve().parent.parent
root=pathlib.Path(tempfile.mkdtemp(prefix='wv-db-',dir='/tmp')).resolve()
os.chmod(root,0o700)
server=None
try:
    def quiet(args):
        subprocess.run(args,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.PIPE)
    openssl='/opt/homebrew/bin/openssl'
    quiet([openssl,'req','-x509','-newkey','rsa:2048','-nodes','-keyout',str(root/'ca.key'),'-out',str(root/'ca.crt'),'-days','1','-subj','/CN=WorkflowVentasLocalTestCA'])
    quiet([openssl,'req','-newkey','rsa:2048','-nodes','-keyout',str(root/'server.key'),'-out',str(root/'server.csr'),'-subj','/CN=127.0.0.1'])
    (root/'extensions').write_text('subjectAltName=IP:127.0.0.1,DNS:localhost\nextendedKeyUsage=serverAuth\n')
    quiet([openssl,'x509','-req','-in',str(root/'server.csr'),'-CA',str(root/'ca.crt'),'-CAkey',str(root/'ca.key'),'-CAcreateserial','-out',str(root/'server.crt'),'-days','1','-extfile',str(root/'extensions')])
    quiet(['/opt/homebrew/bin/mariadb-install-db','--no-defaults','--datadir='+str(root/'data'),'--basedir=/opt/homebrew/opt/mariadb','--auth-root-authentication-method=normal','--skip-test-db'])
    for attempt in range(100):
        sock=socket.socket();port=49152+secrets.randbelow(16000)
        try: sock.bind(('127.0.0.1',port));sock.close();break
        except OSError: sock.close()
    else: raise RuntimeError('No hay puerto de prueba disponible.')
    server=subprocess.Popen(['/opt/homebrew/bin/mariadbd','--no-defaults','--basedir=/opt/homebrew/opt/mariadb','--datadir='+str(root/'data'),'--socket='+str(root/'db.sock'),'--pid-file='+str(root/'db.pid'),'--port='+str(port),'--bind-address=127.0.0.1','--skip-name-resolve','--ssl-ca='+str(root/'ca.crt'),'--ssl-cert='+str(root/'server.crt'),'--ssl-key='+str(root/'server.key'),'--log-error='+str(root/'server.log')],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    client=['/opt/homebrew/bin/mariadb','--no-defaults','--protocol=SOCKET','--socket='+str(root/'db.sock'),'--user=root','--batch','--raw','--skip-column-names']
    for attempt in range(100):
        if server.poll() is not None:raise RuntimeError('El servidor descartable no arrancó.')
        ready=subprocess.run(client,input='SELECT @@datadir;',capture_output=True,text=True)
        if ready.returncode==0:break
        time.sleep(.1)
    else:raise RuntimeError('Timeout del servidor descartable.')
    assert pathlib.Path(ready.stdout.strip()).resolve()==root/'data'
    grants=((repo/'scripts/sql/create-sales-user.sql').read_text()+'\n'+(repo/'scripts/sql/enable-sales-tags.sql').read_text()).replace('IP_DE_ESTA_MAC','127.0.0.1').replace('COMPLETAR_PASSWORD','workflow-local-fixture-only')
    prospect_names=re.search(r'SELECT \(([^)]+)\)',grants)[1].split(',')
    definitions=[]
    for name in prospect_names:
        if name=='ID_Prospecto':kind='INT NOT NULL AUTO_INCREMENT PRIMARY KEY'
        elif name.startswith('ID_'):kind='INT DEFAULT 1' if name=='ID_ProspectoEstado' else 'INT'
        elif name=='Activo':kind="BIT DEFAULT b'1'"
        elif name.startswith('Fecha_'):kind='DATE'
        elif name.startswith('Hora_'):kind='TIME'
        elif name.startswith('fecha_'):kind='DATETIME'
        elif name.startswith(('Interes_','Es_')):kind='INT DEFAULT 0'
        elif name.startswith('Notas'):kind='TEXT'
        else:kind='VARCHAR(255)'
        definitions.append('`'+name+'` '+kind)
    definitions+=['DNI VARCHAR(255)','Clave_Fiscal VARCHAR(255)']
    sql='CREATE DATABASE xsoft CHARACTER SET utf8mb4;\nCREATE TABLE xsoft.t_emp_Prospecto ('+','.join(definitions)+') ENGINE=InnoDB;\n'
    sql+='CREATE TABLE xsoft.t_emp_ProspectoSeguimiento (ID_ProspectoSeguimiento INT AUTO_INCREMENT PRIMARY KEY,ID_Prospecto INT,Comentarios TEXT,ID_TipoSeguimiento INT,ID_EstadoProspecto INT,Link VARCHAR(1000),activo BIT DEFAULT 1,usuario_insert VARCHAR(55),fecha_insert DATETIME) ENGINE=InnoDB;\n'
    sql+='CREATE TABLE xsoft.t_emp_ProspectoEtiqueta (ID_ProspectoEtiqueta INT AUTO_INCREMENT PRIMARY KEY, ID_Empresa INT NOT NULL,ID_UsuarioAmbito INT NOT NULL DEFAULT 0,Nombre VARCHAR(80) NOT NULL,activo TINYINT DEFAULT 1,usuario_insert VARCHAR(255) NOT NULL,fecha_insert DATETIME NOT NULL, UNIQUE KEY uk_prospecto_etiqueta_ambito(ID_Empresa,ID_UsuarioAmbito,Nombre)) ENGINE=InnoDB;\n'
    sql+='CREATE TABLE xsoft.t_emp_ProspectoEtiquetaRelacion (ID_Prospecto INT NOT NULL,ID_ProspectoEtiqueta INT NOT NULL,usuario_insert VARCHAR(255) NOT NULL,fecha_insert DATETIME NOT NULL,PRIMARY KEY(ID_Prospecto,ID_ProspectoEtiqueta)) ENGINE=InnoDB;\n'
    for table,key in [('t_emp_ProspectoEstado','ID_ProspectoEstado'),('t_emp_ProspectoOrigen','ID_ProspectoOrigen'),('t_emp_ProspectoTipo','ID_TipoProspecto'),('t_emp_TipoSeguimiento','ID_TipoSeguimiento'),('t_mae_Rubro','ID_Rubro')]:
        sql+=f'CREATE TABLE xsoft.{table} ({key} INT PRIMARY KEY,Nombre VARCHAR(255)) ENGINE=InnoDB; INSERT INTO xsoft.{table} VALUES (1,\'Prueba\');\n'
    sql+="INSERT INTO xsoft.t_emp_Prospecto(Nombre_Contacto,Telefono,ID_Usuario,ID_Rubro) VALUES ('Otro vendedor','5491155559999',999,1),('Duplicado 1','5491155558888',405,1),('Duplicado 2','5491155558888',405,1);\n"
    created=subprocess.run(client,input=sql+grants,text=True,capture_output=True)
    if created.returncode:raise RuntimeError('No se pudo preparar la BD descartable: '+created.stderr)
    env=os.environ.copy();env.update(WORKFLOW_TEST_DB_ROOT=str(root),WORKFLOW_TEST_DB_PORT=str(port))
    print('Probando únicamente MariaDB descartable en 127.0.0.1 con TLS.',flush=True)
    result=subprocess.run(['swift','test'],cwd=repo,env=env)
    raise SystemExit(result.returncode)
finally:
    if server is not None and server.poll() is None:
        server.terminate()
        try:server.wait(timeout=10)
        except subprocess.TimeoutExpired:server.kill();server.wait()
    shutil.rmtree(root)
