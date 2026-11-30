#!/usr/bin/env bash
# Contrôle des PDF d'exemple du bulletin « Modèle Guinée » : texte réellement
# imprimé (extrait avec pdftotext) et nombre de pages (pdfinfo).
# Usage : bash tool/controle_pdf_guinee.sh [dossier]   (par défaut : captures)
set -u
dossier="${1:-captures}"
echec=0

texte() { pdftotext -layout "$dossier/$1.pdf" - 2>/dev/null | tr -s ' \t' ' '; }
pages() { pdfinfo "$dossier/$1.pdf" 2>/dev/null | awk '/^Pages:/ {print $2}'; }

# controler <fichier> <texte attendu>...
controler() {
  local f="$1"; shift
  if [ ! -f "$dossier/$f.pdf" ]; then
    echo "ECHEC : $f.pdf n'existe pas"; echec=1; return
  fi
  local t; t="$(texte "$f")"
  for attendu in "$@"; do
    if ! printf '%s\n' "$t" | grep -qF -- "$attendu"; then
      echo "ECHEC : $f.pdf ne contient pas « $attendu »"; echec=1
    fi
  done
}

# nb_pages <fichier> <nombre attendu>
nb_pages() {
  local n; n="$(pages "$1")"
  if [ "$n" != "$2" ]; then
    echo "ECHEC : $1.pdf a ${n:-?} page(s), attendu $2"; echec=1
  fi
}

entete=("MEPU-A" "IRE : CONAKRY" "DEP/DCE : TOMBOLIA" "RÉPUBLIQUE DE GUINÉE"
  "Travail-Justice-Solidarité" "COMPLEXE SCOLAIRE NIALY"
  "Excellence – Rigueur – Qualité")
bloc_eleve=("Matricule :" "Nom :" "Prénom :" "Né(e) le :" "Évaluation :" "Année Scolaire :" "Classe :")
pied=("CONAKRY, le 17/11/2025" "PARENT/TUTEUR(RICE)" "Le Directeur Général")
synthese=("MOYENNE GENERALE :" "RANG :" "APPRECIATION" "MENTION :")

controler guinee_mensuel "${entete[@]}" "${bloc_eleve[@]}" "${pied[@]}" "${synthese[@]}" \
  "BULLETIN DE NOTES MENSUEL" "MATIÈRES" "COEFFICIENT" "NOTES" "APPRÉCIATION" "TOTAUX" \
  "Géographie" "Mathématique" "Dictée et Questions" "Novembre" "2025-2026" "2026-0012" "DIALLO"
controler guinee_mensuel_vide "${entete[@]}" "${bloc_eleve[@]}" "${pied[@]}" "${synthese[@]}" \
  "BULLETIN DE NOTES MENSUEL" "TOTAUX"
controler guinee_mensuel_abs "ABS" "DISP"
controler guinee_composition "BULLETIN DE COMPOSITION n° 2" "TOTAUX"
controler guinee_semestre1 "BULLETIN DU SEMESTRE 1" "COMPO" "OCT." "NOV." "DÉC." "ABS" "MOYENNE" "RANG" "TOTAUX"
controler guinee_semestre2 "BULLETIN DU SEMESTRE 2" "COMPO" "FÉVR." "MARS" "AVR." "MAI"
controler guinee_coefficient_varie "BULLETIN DU SEMESTRE 1" "TOTAUX" "* Le coefficient de cette matière"
controler bulletin_coefficient_varie "* Le coefficient de cette matière"
controler guinee_annuel "BULLETIN ANNUEL" "SEMESTRE" "ANNUELLE" \
  "DÉCISION DU CONSEIL DE CLASSE" "Félicitations du conseil de classe"
controler guinee_annuel_primaire "BULLETIN ANNUEL" "COMPO"
controler guinee_15_matieres_longues "BULLETIN DE NOTES MENSUEL" "TOTAUX" "MOYENNE GENERALE :"
controler guinee_sans_images "${entete[@]}" "BULLETIN DE NOTES MENSUEL"

# Une page par élève.
for f in guinee_mensuel guinee_mensuel_vide guinee_mensuel_abs guinee_composition \
  guinee_semestre1 guinee_semestre2 guinee_coefficient_varie guinee_annuel guinee_annuel_primaire \
  guinee_15_matieres_longues guinee_30_matieres guinee_sans_images; do
  nb_pages "$f" 1
done
nb_pages guinee_classe 5

if [ "$echec" -ne 0 ]; then
  echo "Le contrôle des bulletins « Modèle Guinée » a échoué."
  exit 1
fi
echo "Contrôle des bulletins « Modèle Guinée » : tout est présent, une page par élève."
